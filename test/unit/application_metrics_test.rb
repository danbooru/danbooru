require "test_helper"

class ApplicationMetricsTest < ActiveSupport::TestCase
  # The value of the instance-wide counter with the given labels, as reported by the master.
  def total(name, labels = @labels)
    @master.instance_process_metrics[name].values.find { |value| value.labels == labels }&.value
  end

  context "ApplicationMetrics" do
    setup do
      @master = ApplicationMetrics.new.tap { |m| m.puma_worker_id = "master" }
      @worker = ApplicationMetrics.new.tap { |m| m.puma_worker_id = "3" }
      Puma.stubs(:stats_hash).returns({ started_at: Time.now.utc.iso8601, workers: 1, worker_status: [] })
      Process.stubs(:ppid).returns(Process.pid) # The worker is a child of the master
      @labels = { method: "GET", controller: "posts", action: "index", format: "text/html", status: "200" }

      DRbObject.stubs(:new_with_uri).with("drbunix:tmp/drb-process-metrics-#{Process.pid}-master.sock").returns(@master)
      DRbObject.stubs(:new_with_uri).with("drbunix:tmp/drb-process-metrics-#{Process.pid}-3.sock").returns(@worker)
      Dir.stubs(:glob).with("tmp/drb-process-metrics-#{Process.pid}-*.sock").returns(["tmp/drb-process-metrics-#{Process.pid}-3.sock", "tmp/drb-process-metrics-#{Process.pid}-master.sock"])
    end

    context "#poll_worker_counters" do
      should "add up the increase in each worker's counters without counting anything twice" do
        @worker[:rails_http_requests_total][@labels].increment(5)
        @worker[:rails_http_request_duration_seconds][**@labels, duration: "cpu"].increment(1.5)
        @master.poll_worker_counters
        @master.poll_worker_counters

        assert_equal(5, total(:rails_http_requests_total))
        assert_equal(1.5, total(:rails_http_request_duration_seconds, { **@labels, duration: "cpu" }))

        @worker[:rails_http_requests_total][@labels].increment(3)
        @master.poll_worker_counters

        assert_equal(8, total(:rails_http_requests_total))
      end

      should "keep the counts from a worker that was replaced by a new process" do
        @master.absorb_counter_snapshot(100, { rails_http_requests_total: { @labels => 10 }})
        @master.absorb_counter_snapshot(200, { rails_http_requests_total: { @labels => 2 }})

        assert_equal(12, total(:rails_http_requests_total))
      end

      should "never decrease the totals if a PID is reused by a new worker" do
        @master.absorb_counter_snapshot(100, { rails_http_requests_total: { @labels => 10 }})
        @master.absorb_counter_snapshot(100, { rails_http_requests_total: { @labels => 3 }})

        assert_equal(10, total(:rails_http_requests_total))
      end

      should "skip workers that can't be reached" do
        DRbObject.stubs(:new_with_uri).with("drbunix:tmp/drb-process-metrics-#{Process.pid}-3.sock").raises(DRb::DRbConnError)

        assert_nothing_raised { @master.poll_worker_counters }
      end
    end

    context "#retire_worker_metrics" do
      should "send the worker's final counts to the master" do
        @worker[:rails_http_requests_total][@labels].increment(5)
        @master.poll_worker_counters
        @worker[:rails_http_requests_total][@labels].increment(2)
        @worker.retire_worker_metrics

        assert_equal(7, total(:rails_http_requests_total))
      end

      should "not raise if the master is unreachable" do
        DRbObject.stubs(:new_with_uri).with("drbunix:tmp/drb-process-metrics-#{Process.pid}-master.sock").raises(DRb::DRbConnError)

        assert_nothing_raised { @worker.retire_worker_metrics }
      end
    end

    context "#application_metrics" do
      should "count records by status and type" do
        create(:artist, is_deleted: true)
        create(:comment, is_deleted: true)
        create(:private_favorite_group)
        as(create(:user)) { create(:pool, is_deleted: true, category: "collection") }
        create(:media_asset, file_ext: "mp4", duration: 12.5)
        create(:media_asset, file_ext: "jpg")
        create(:wiki_page, is_deleted: true)
        create(:comment_vote, score: 1)
        create(:comment_vote, score: -1)
        create(:comment_vote, score: -1)

        prom = ApplicationMetrics.new.application_metrics.to_prom

        assert_match(/^danbooru_artists_total\{status="deleted"\} 1$/, prom)
        assert_match(/^danbooru_comments_total\{status="deleted"\} 1$/, prom)
        assert_match(/^danbooru_comment_votes_total\{type="up"\} 1$/, prom)
        assert_match(/^danbooru_comment_votes_total\{type="down"\} 2$/, prom)
        assert_match(/^danbooru_favorite_groups_total\{status="private"\} 1$/, prom)
        assert_match(/^danbooru_pools_total\{status="deleted", category="collection"\} 1$/, prom)
        assert_match(/^danbooru_media_assets_duration_seconds_total\{file_ext="mp4"\} 12.5$/, prom)
        assert_no_match(/^danbooru_media_assets_duration_seconds_total\{file_ext="jpg"\}/, prom)
        assert_match(/^danbooru_wiki_pages_total\{status="deleted"\} 1$/, prom)
      end
    end

    context "#update_process_metrics" do
      should "work when YJIT is disabled" do
        RubyVM::YJIT.stubs(:runtime_stats).returns(nil)

        prom = @worker.update_process_metrics.to_prom

        assert_match(/^ruby_yjit_enabled\{worker="3"\} 0$/, prom)
      end

      should "report each series only once when the metrics of the master and a worker are combined" do
        Puma.stubs(:stats_hash).returns({ started_at: Time.now.utc.iso8601, workers: 1, worker_status: [] }) # Puma isn't running in tests
        master = ApplicationMetrics.new.tap { |metrics| metrics.puma_worker_id = "master" }
        worker = ApplicationMetrics.new.tap { |metrics| metrics.puma_worker_id = "3" }

        prom = master.update_process_metrics.merge(worker.update_process_metrics).to_prom
        series = prom.lines.grep_v(/\A(#|$)/).map { |line| line.rpartition(" ").first }

        assert_includes(series, %{ruby_pid{worker="master"}})
        assert_includes(series, %{ruby_pid{worker="3"}})
        assert_equal([], series.tally.select { |_, count| count > 1 }.keys)
      end
    end

    context "#instance_process_metrics" do
      should "report the summed counters from the master and only the other metrics from the workers" do
        gc_stats = GC.stat.merge(minor_gc_count: 100)
        GC.stubs(:stat).returns(gc_stats)
        @worker[:rails_http_requests_total][@labels].increment(5)
        @worker[:ruby_gc_total][{}].increment(100)
        @master.poll_worker_counters

        master_prom = @master.instance_process_metrics.to_prom
        worker_prom = @worker.instance_process_metrics.to_prom

        assert_includes(master_prom, %{rails_http_requests_total{method="GET", controller="posts", action="index", format="text/html", status="200"} 5})
        assert_no_match(/^rails_http_requests_total/, worker_prom)
        assert_match(/^ruby_gc_total\{worker="3"\} 100$/, worker_prom)
        assert_match(/^ruby_gc_total\{worker="master", type="minor"\} 100$/, master_prom)
        assert_no_match(/^ruby_gc_total\{worker="3"[,}]/, master_prom)
      end

      should "report the summed histograms from the master" do
        @worker[:rails_http_request_queue_duration_seconds].observe(0.003)
        @master.poll_worker_counters
        @worker[:rails_http_request_queue_duration_seconds].observe(0.2)
        @master.poll_worker_counters

        master_prom = @master.instance_process_metrics.to_prom
        worker_prom = @worker.instance_process_metrics.to_prom

        assert_includes(master_prom, "# TYPE rails_http_request_queue_duration_seconds histogram")
        assert_includes(master_prom, %{rails_http_request_queue_duration_seconds_bucket{le="0.001"} 0})
        assert_includes(master_prom, %{rails_http_request_queue_duration_seconds_bucket{le="0.005"} 1})
        assert_includes(master_prom, %{rails_http_request_queue_duration_seconds_bucket{le="0.25"} 2})
        assert_includes(master_prom, %{rails_http_request_queue_duration_seconds_bucket{le="+Inf"} 2})
        assert_includes(master_prom, %{rails_http_request_queue_duration_seconds_sum 0.203})
        assert_includes(master_prom, %{rails_http_request_queue_duration_seconds_count 2})
        assert_no_match(/^rails_http_request_queue_duration_seconds/, worker_prom)
      end
    end

    context "#instance_process_metrics" do
      should "include the counters when the process isn't part of a Puma server" do
        metrics = ApplicationMetrics.new
        metrics.stubs(:puma_running?).returns(false)
        metrics[:rails_http_requests_total][@labels].increment(5)

        assert_equal(5, metrics.instance_process_metrics[:rails_http_requests_total][@labels].value)
      end
    end

    context "#instance_metrics" do
      should "combine the metrics from the master and the workers" do
        @worker[:rails_http_requests_total][@labels].increment(5)
        @master.poll_worker_counters

        prom = @worker.instance_metrics.to_prom

        assert_match(/^ruby_pid\{worker="master"\} \d+$/, prom)
        assert_match(/^ruby_pid\{worker="3"\} \d+$/, prom)
        assert_match(/^rails_http_requests_total\{.*\} 5$/, prom)
      end

      should "leave out workers that can't be reached" do
        DRbObject.stubs(:new_with_uri).with("drbunix:tmp/drb-process-metrics-#{Process.pid}-3.sock").raises(DRb::DRbConnError)

        prom = @master.instance_metrics.to_prom

        assert_match(/^ruby_pid\{worker="master"\} \d+$/, prom)
        assert_no_match(/^ruby_pid\{worker="3"\}/, prom)
      end
    end
  end
end
