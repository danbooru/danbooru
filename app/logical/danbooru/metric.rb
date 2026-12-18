# frozen_string_literal: true

# The Danbooru::Metric class is used for tracking various application metrics and exposing them in Prometheus format at /metrics.
#
# A Metric consists of a name, an optional set of labels, and a value for each unique set of labels.
#
# This is modeled after the Prometheus library, but we implement it ourselves because the Prometheus format is very simple.
#
# @example
#
#   # Define a new metric.
#   metrics = Danbooru::Metric::Set.new({
#     http_requests_total: [:counter, "The total number of HTTP requests received"]
#   }, labels: { env: "production" } )
#
#   # Increment it for every HTTP request.
#   metrics[:http_requests_total][method: "GET"].increment
#   metrics[:http_requests_total][method: "GET"].increment
#   metrics[:http_requests_total][method: "POST"].increment
#
#   # Dump all metrics in Prometheus format (see output below)
#   puts metrics.to_prom
#
#     # TYPE http_requests_total counter
#     # HELP http_requests_total The total number of HTTP requests received
#     http_requests_total{env="production", method="GET"} 2
#     http_requests_total{env="production", method="POST"} 1
#
#   # Histograms count how many observations fall into each bucket.
#   metrics.register([{ name: :http_request_duration_seconds, type: :histogram, buckets: [0.1, 1], help: "..." }])
#   metrics[:http_request_duration_seconds].observe(0.5, method: "GET")
#
#     # TYPE http_request_duration_seconds histogram
#     http_request_duration_seconds_bucket{method="GET", le="0.1"} 0
#     http_request_duration_seconds_bucket{method="GET", le="1"} 1
#     http_request_duration_seconds_bucket{method="GET", le="+Inf"} 1
#     http_request_duration_seconds_sum{method="GET"} 0.5
#     http_request_duration_seconds_count{method="GET"} 1
#
# @see https://prometheus.io/docs/concepts/data_model/
# @see https://github.com/OpenObservability/OpenMetrics/blob/main/specification/OpenMetrics.txt
# @see https://github.com/prometheus/client_ruby
# @see app/controllers/metrics_controller.rb
module Danbooru
  class Metric
    include ActiveModel::Serializers::JSON
    include ActiveModel::Serializers::Xml

    attr_reader :name, :type, :help, :labels, :buckets, :default_value, :value_hash
    protected attr_writer :labels, :value_hash
    delegate :increment, :set, to: :default_value

    # @rbs name: Symbol -- The name of the metric.
    # @rbs type: Symbol -- The type of the metric (:counter, :gauge, or :histogram).
    # @rbs help: String? -- The help text for the metric.
    # @rbs labels: Hash[Symbol, untyped] -- An optional set of labels for the metric.
    # @rbs buckets: Array[Numeric]? -- The upper bounds of the buckets, in increasing order, for histograms.
    def initialize(name, type: :counter, help: nil, labels: {}, buckets: nil)
      @name = name.to_sym
      @type = type
      @help = help
      @labels = labels.transform_values(&:to_s).compact_blank
      @buckets = buckets
      @value_hash = {}
    end

    # Return the metric value with the given labels. For example, `metrics[:http_requests_total][method: "GET"].increment`
    # increments the `http_requests_total{method="GET"}` counter.
    #
    # A new metric value with be created if one with the given labels doesn't exist.
    #
    # @rbs labels: Hash[Symbol, untyped] -- The set of labels for the metric.
    # @rbs return: Metric::Value -- The metric value with the given labels.
    def [](labels = {})
      value_labels = self.labels.merge(labels)
      value_hash[value_labels] ||= Value.new(self, labels: value_labels)
    end

    # Record an observation in a histogram.
    #
    # A histogram is stored as a counter for each bucket with an `le` label, plus a counter for the sum of the
    # observations with an `le="sum"` label. Storing them as plain counters lets them be added up across processes like
    # any other counter.
    #
    # Each observation is only counted in the first bucket it fits in, and `#to_prom` adds them up into cumulative
    # buckets. That way a scrape that happens in the middle of an observation can't see the buckets out of order.
    #
    # @rbs value: Numeric -- The observed value.
    # @rbs labels: Hash[Symbol, untyped] -- The set of labels for the observation.
    def observe(value, labels = {})
      raise ArgumentError, "#{name} is not a histogram" unless type == :histogram

      bound = buckets.find { |bucket| value <= bucket } || "+Inf"
      self[**labels, le: bound.to_s].increment
      self[**labels, le: "sum"].increment(value)
    end

    # The set of values for this metric.
    def values #: Array[Metric::Value]
      value_hash.values
    end

    # Return a new Metric formed by merging the other metrics into a copy of this metric.
    #
    # @rbs *metrics: Metric -- The other metrics to merge into this metric.
    # @rbs return: Metric -- The merged metric.
    def merge(*metrics)
      new_metric = dup

      new_metric.value_hash = new_metric.value_hash.merge(*metrics.map(&:value_hash))
      new_metric.labels = new_metric.labels.merge(*metrics.map(&:labels))

      new_metric
    end

    # The metric's name, in a human-readable format (e.g. danbooru_posts_total becomes "Posts").
    def pretty_name #: String
      name.to_s.delete_prefix("danbooru_").gsub(/_(bytes|seconds|total)/, "").humanize
    end

    # The metric in Prometheus format.
    def to_prom #: String
      str = +""
      str << "# HELP #{name} #{help}\n" if help
      str << "# TYPE #{name} #{type}\n"

      if type == :histogram
        str << histogram_lines.join("\n")
      else
        str << (values.sort.map(&:to_prom).join("\n").presence || Value.new(self, labels: labels).to_prom)
      end

      str
    end

    # The histogram's `_bucket`, `_sum`, and `_count` lines in Prometheus format, with the buckets of each set of labels
    # in increasing order.
    def histogram_lines #: Array[String]
      values.group_by { |value| value.labels.except(:le) }.sort_by { |labels, _| labels.to_a }.flat_map do |labels, group|
        counts = group.to_h { |value| [value.labels[:le], value.value] }
        total = 0

        bucket_lines = [*buckets.map(&:to_s), "+Inf"].map do |le|
          total += counts[le] || 0
          Value.new(self, total, labels: { **labels, le: le }).to_prom.sub(name.to_s, "#{name}_bucket")
        end

        sum_line = Value.new(self, counts["sum"] || 0, labels: labels).to_prom.sub(name.to_s, "#{name}_sum")
        count_line = Value.new(self, total, labels: labels).to_prom.sub(name.to_s, "#{name}_count")

        [*bucket_lines, sum_line, count_line]
      end
    end

    # A DataFrame containing the metric's labels and values.
    def to_dataframe #: Danbooru::DataFrame
      data = values.map { |metric_value| { **labels, **metric_value.labels, value: metric_value.value } }
      Danbooru::DataFrame.new(data)
    end

    # The default value for metrics without any labels. For example, `metrics[:http_requests_total].increment`
    # increments the `http_request_total` counter without giving it any labels.
    #
    # @rbs return: Metric::Value -- The default label-less value.
    def default_value
      @default_value ||= (value_hash[{}] ||= Value.new(self, labels: labels))
    end

    # @rbs return: Hash[untyped, untyped] -- The metric's data (used by #to_json and #to_xml).
    def serializable_hash(*options)
      {
        name: name,
        type: type,
        help: help,
        labels: labels,
        values: values,
      }
    end
  end

  # A Metric::Set represents a collection of related metrics.
  class Metric
    class Set
      # The metrics in the set, keyed by metric name.
      attr_reader :metrics #: Hash[Symbol, Metric]

      # The time when the metrics were last updated. Manually updated by the caller.
      attr_accessor :updated_at #: Time?

      protected attr_writer :metrics

      delegate :[], to: :metrics

      # Create a new metric set, optionally registering a set of metrics at the same time.
      def initialize(...)
        @metrics = {}
        @updated_at = nil
        register(...)
      end

      # Add a new group of metrics to the set.
      #
      # @rbs definitions: Array[Hash[untyped, untyped]] -- The array of metric definitions.
      # @rbs labels: Hash[Symbol, untyped] -- An optional set of labels to apply to each metric.
      # @rbs return: Metric::Set -- The metric set.
      def register(definitions = [], labels: {})
        definitions.each do |definition|
          metrics[definition[:name]] = Metric.new(definition[:name], type: definition[:type], help: definition[:help], labels: labels, buckets: definition[:buckets])
        end

        self
      end

      # Set a group of metrics to the given values.
      #
      # @rbs values: Hash[Symbol, (Integer | Float | bool)?] -- A hash of (metric name, value) pairs.
      # @rbs labels: Hash[Symbol, untyped] -- An optional list of labels to apply to all metrics.
      def set(values, labels = {})
        values.each do |name, value|
          metrics[name][labels].set(value)
        end
      end

      # Return a new Metric::Set formed by merging the other metric sets into a copy of this metric set.
      #
      # @rbs *other_metric_sets: Metric::Set -- The other metric sets to merge into this set.
      # @rbs return: Metric::Set -- The merged metric set.
      def merge(*other_metric_sets)
        new_metric_set = dup

        new_metric_set.metrics = metrics.merge(*other_metric_sets.map(&:metrics)) do |name, old_metric, new_metric|
          old_metric.merge(new_metric)
        end

        new_metric_set
      end

      # @rbs *names: Symbol -- The names of the metrics to leave out.
      # @rbs return: Metric::Set -- A copy of this metric set without the given metrics.
      def except(*names)
        new_metric_set = dup
        new_metric_set.metrics = metrics.except(*names)
        new_metric_set
      end

      # The set of metrics in Prometheus format.
      def to_prom #: String
        metrics.values.map(&:to_prom).join("\n\n")
      end
    end
  end

  # A Metric::Value is a single value belonging to a metric. A metric may have multiple values, one for each unique set of labels.
  class Metric
    class Value
      include ActiveModel::Serializers::JSON
      include ActiveModel::Serializers::Xml
      include Comparable

      attr_reader :name, :labels, :value

      # @rbs metric: Metric -- The Metric this value belongs to.
      # @rbs value: Integer | Float -- The initial value of the metric.
      # @rbs labels: Hash[Symbol, untyped] -- An optional set of labels for the metric value.
      def initialize(metric, value = 0, labels: {})
        @name = metric.name
        @value = value
        @labels = labels.transform_values(&:to_s).compact_blank
      end

      # @rbs val: (Integer | Float | bool)? -- The new value of the metric.
      def set(val)
        case val
        when Integer, Float
          @value = val
        when true
          @value = 1
        when false
          @value = 0
        when nil
          @value = 0
        else
          raise ArgumentError
        end

        self
      end

      # @rbs val: Integer | Float -- The amount to increment the metric by.
      def increment(val = 1)
        @value += val
        self
      end

      # Record time spent executing the given block.
      def increment_duration(&block)
        start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        yield
      ensure
        finish = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        increment(finish - start)
      end

      # The metric labels, in `{name="value"}` format. Quotes, newlines, and backslashes are backslash-escaped.
      def label_string #: String
        @label_string ||=
          if labels.blank?
            ""
          else
            "{" + labels.merge(labels).map do |name, value|
              %{#{name}="#{value.to_s.gsub(/([\\"])/, '\\\\\1').gsub(/\n/, '\\n')}"}
            end.join(", ") + "}"
          end
      end

      # @rbs other: Metric::Value -- The other metric value to compare to.
      # @rbs return: Integer? -- 1, 0, or -1, or nil if `other` isn't a Metric::Value.
      def <=>(other)
        [name, labels.to_a, value] <=> [other.name, other.labels.to_a, other.value] if other.is_a?(Value)
      end

      # The metric in Prometheus format (e.g. `http_requests_total{env="production", method="GET"} 42`).
      def to_prom #: String
        "#{name}#{label_string} #{value}"
      end

      # @rbs return: Hash[untyped, untyped] -- The metric value's data (used by #to_json and #to_xml).
      def serializable_hash(*options)
        { labels: labels, value: value }
      end
    end
  end
end
