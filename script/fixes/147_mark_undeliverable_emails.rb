#!/usr/bin/env ruby
# frozen_string_literal: true

require_relative "base"

# Marks email addresses as undeliverable when they're invalid, when their domain can't receive mail, when they're at an
# obvious typo of a big provider's domain (gmial.com, hotmail.cm), or when they're at a placeholder domain (asdf.com).
# The addresses aren't corrected, because whoever owns the corrected address could then reset the account's password.
# Addresses whose owner clicked a verification link are left alone.
#
# Run with FIX=true to make the changes, after confirming. It looks up each domain's MX record, so expect it to take a
# while.

fix = ENV.fetch("FIX", "false").truthy?

# Domains of known email providers. They aren't typos, and they aren't looked up, so a DNS failure can't mark them.
KNOWN_DOMAINS = (Danbooru::EmailAddress::NONDISPOSABLE_DOMAINS + Danbooru::EmailAddress::CANONICAL_DOMAINS.to_a.flatten).uniq

# Big providers. Short names like aol.com, live.com, and qq.com are left out, because too many real domains are one
# letter away from them.
PROVIDERS = KNOWN_DOMAINS.select do |domain|
  PublicSuffix.parse(domain, ignore_private: true).sld.size >= 5
end

# Real domains that are one letter away from a provider.
REAL_DOMAINS = %w[y7mail.com earthling.net mailo.com gail.com]

# Country domains that are nearly always typos of .com.
COM_TYPOS = %w[co cm om]

# Domains people make up to skip entering a real address. Some of them are real domains belonging to someone else.
PLACEHOLDER_DOMAINS = %w[
  example.com example.net example.org test.com asdf.com asd.com qwe.com abc.com aaa.com xxx.com a.com 123.com
  fake.com no.com none.com nomail.com noemail.com
]

# Optimal string alignment distance: the Levenshtein distance, plus swapping two adjacent letters.
def edit_distance(a, b)
  d = Array.new(a.size + 1) { |i| Array.new(b.size + 1) { |j| [i, j].min.zero? ? i + j : 0 } }

  (1..a.size).each do |i|
    (1..b.size).each do |j|
      cost = (a[i - 1] == b[j - 1]) ? 0 : 1
      d[i][j] = [d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + cost].min
      d[i][j] = [d[i][j], d[i - 2][j - 2] + 1].min if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]
    end
  end

  d[a.size][b.size]
end

# @return [String, nil] The provider's domain if the domain is a typo of it, or nil if it isn't a typo.
def typo_of(domain)
  return nil if domain.in?(KNOWN_DOMAINS) || domain.in?(REAL_DOMAINS)

  provider = PROVIDERS.find { |p| (domain.size - p.size).abs <= 1 && edit_distance(domain, p) == 1 }
  return nil if provider.nil?

  parsed = PublicSuffix.parse(domain, ignore_private: true) if PublicSuffix.valid?(domain, ignore_private: true)
  provider_sld = PublicSuffix.parse(provider, ignore_private: true).sld

  # yahoo.gr and hotmail.ch are real, but hotmail.cm and gmail.cim aren't.
  return nil if parsed&.sld == provider_sld && PublicSuffix.valid?(domain, default_rule: nil, ignore_private: true) && !parsed.tld.in?(COM_TYPOS)

  # hmail.com, tmail.com, etc. are real domains as well as typos of gmail.com.
  return nil if parsed&.sld.to_s.match?(/\A[a-z]mail\z/) && parsed.sld != provider_sld

  provider
end

# @return [Symbol] :ok if the domain has a mail server, :none if it doesn't (it doesn't exist, its DNS is broken, it has
#   no MX record, or its MX record is the null MX), or :unknown if the lookup timed out. Like signups, a domain with only
#   an A record counts as having no mail server.
def mail_server(domain)
  dns = Resolv::DNS.new
  dns.timeouts = [3, 6]

  # The trailing dot keeps the pod's DNS search domains from being tried.
  exchanges = dns.getresources("#{domain}.", Resolv::DNS::Resource::IN::MX).map { |mx| mx.exchange.to_s }
  exchanges.any?(&:present?) ? :ok : :none
rescue Resolv::ResolvError, Resolv::ResolvTimeout
  :unknown
end

# @return [String, nil] Why mail to the domain can't be delivered, or nil if it can.
def domain_problem(domain)
  return nil if domain.in?(KNOWN_DOMAINS)
  return "placeholder" if domain.in?(PLACEHOLDER_DOMAINS)
  typo = typo_of(domain)
  return "typo of #{typo}" if typo.present?

  # Check twice, so a passing DNS failure doesn't mark a working domain.
  "no mail server" if 2.times.all? { mail_server(domain) == :none }
end

verified_by_link = UserEvent.email_verification.distinct.pluck(:user_id).to_set
emails = EmailAddress.where(is_deliverable: true).pluck(:id, :user_id, :address, :is_verified)
by_domain = emails.group_by { |_, _, address, _| address.to_s.split("@").last.to_s.downcase }
counts = Hash.new(0)
bad_emails = []

# The DNS lookups take a long time, so do them outside a transaction, and only open one for the updates.
by_domain.keys.sort.each_with_index do |domain, n|
  puts "Checked #{n} of #{by_domain.size} domains" if (n % 1000).zero?

  # Invalid addresses are marked anyway, so only look up domains that have a valid address.
  domain_reason = domain_problem(domain) if by_domain[domain].any? { |_, _, address, _| Danbooru::EmailAddress.is_valid?(address) }

  by_domain[domain].each do |id, user_id, address, is_verified|
    reason = Danbooru::EmailAddress.is_valid?(address) ? domain_reason : "invalid"
    next if reason.nil?

    if user_id.in?(verified_by_link)
      counts["skipped, verified by link"] += 1
      next
    end

    puts({ id: id, user_id: user_id, domain: domain, verified: is_verified, reason: reason })
    counts[reason.start_with?("typo") ? "typo" : reason] += 1
    bad_emails << [id, address]
  end
end

puts counts.inspect
exit if !fix

print "Mark #{bad_emails.size} email addresses undeliverable? (yes/no): "
exit unless $stdin.readline.chomp == "yes"

EmailAddress.transaction do
  # Match on the address too, so addresses changed since they were checked are left alone.
  bad_emails.each_slice(1000) do |batch|
    EmailAddress.where([:id, :address] => batch).where(is_deliverable: true).update_all(is_deliverable: false, updated_at: Time.zone.now)
  end
end

puts "Done."
