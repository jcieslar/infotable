# InfoTable on large collections: seeds the dummy app's database with N users and N posts, then
# times the engine's endpoints in-process through the whole Rack stack (production environment,
# so eager loading, no reloading and quiet logs, like a real deployment).
#
#   ruby script/benchmark.rb --db postgresql --rows 100000
#   ruby script/benchmark.rb --db sqlite3 --rows 1000000 --runs 3 --only export_users,deep_page
#   ruby script/benchmark.rb --db postgresql --rows 100000 --explain sort_unindexed
#   ruby script/benchmark.rb --browser --rows 5000           # infinite scroll in headless Chrome
#   BUNDLE_GEMFILE=<Gemfile that eval_gemfile's ours and adds stackprof> \
#     ruby script/benchmark.rb --rows 100000 --profile export_users
#   ruby script/benchmark.rb --compare before.json,after.json
#   ruby script/benchmark.rb --async --only scope_tabs_totals  # with config.active_record.async_query_executor
#
# Each --rows value gets its own database (PostgreSQL infotable_bench_<rows>, SQLite
# <INFOTABLE_BENCH_DIR or test/dummy/storage>/bench_<rows>.sqlite3), seeded once and reused.
# Every case reports the median and range of its runs, SQL count and time, allocations, and a
# check that the work happened (rows rendered, ids returned, CSV lines streamed).
ENV["BUNDLE_GEMFILE"] ||= File.expand_path("../Gemfile", __dir__)
require "bundler/setup"
require "optparse"
require "json"

options = { db: "postgresql", rows: 100_000, runs: 5, only: nil, json: nil, explain: nil, browser: false, per_page: 200, async: false }
OptionParser.new do |o|
  o.banner = "Usage: ruby script/benchmark.rb [options]"
  o.on("--db NAME", %w[postgresql sqlite3], "postgresql (default) or sqlite3") { options[:db] = _1 }
  o.on("--rows N", Integer, "Users and posts to seed (default 100000)") { options[:rows] = _1 }
  o.on("--runs N", Integer, "Timed runs per case (default 5)") { options[:runs] = _1 }
  o.on("--only LIST", "Comma separated cases to run (default all)") { options[:only] = _1.split(",").map(&:to_sym) }
  o.on("--json PATH", "Also write the results as JSON") { options[:json] = _1 }
  o.on("--explain CASE", "Print the query plan of every query of a case") { options[:explain] = _1.to_sym }
  o.on("--profile CASE", "StackProf wall profile of a case (stackprof Gemfile: see the script header)") { options[:profile] = _1.to_sym }
  o.on("--browser", "Infinite scroll and column changes in headless Chrome") { options[:browser] = true }
  o.on("--per-page N", Integer, "Rows per appended page with --browser (default 200)") { options[:per_page] = _1 }
  o.on("--async", "Give Active Record an async query executor (:global_thread_pool)") { options[:async] = true }
  o.on("--compare BEFORE,AFTER", Array, "Median change between two --json files") { options[:compare] = _1 }
end.parse!(ARGV)

if options[:compare]
  before, after = options[:compare].map { |path| JSON.parse(File.read(path)) }
  keys = (before["cases"].keys | after["cases"].keys)
  puts format("%-22s %12s %12s %8s", "case", "before ms", "after ms", "change")
  keys.each do |key|
    b = before.dig("cases", key, "median_ms")
    a = after.dig("cases", key, "median_ms")
    change = b && a ? format("%+.0f%%", (a - b) / b * 100) : "-"
    puts format("%-22s %12s %12s %8s", key, b&.round(1) || "-", a&.round(1) || "-", change)
  end
  exit
end

root = File.expand_path("..", __dir__)
ENV["RAILS_ENV"] = options[:browser] ? "test" : "production"
ENV["DB"] = "sqlite3" if options[:db] == "sqlite3"
ENV["SECRET_KEY_BASE_DUMMY"] ||= "1"
ENV["RAILS_LOG_LEVEL"] ||= "error"
ENV["DATABASE_URL"] =
  if options[:db] == "sqlite3"
    dir = ENV["INFOTABLE_BENCH_DIR"] || File.join(root, "test/dummy/storage")
    "sqlite3:#{File.join(dir, "bench_#{options[:rows]}.sqlite3")}"
  else
    "postgres:///infotable_bench_#{options[:rows]}#{'?prepared_statements=false' if options[:explain]}"
  end

require File.join(root, "test/dummy/config/application")
Rails.application.config.active_record.async_query_executor = :global_thread_pool if options[:async]
require File.join(root, "test/dummy/config/environment")

module Bench
  module_function

  def connection = ActiveRecord::Base.connection
  def postgresql? = connection.adapter_name.match?(/postg/i)

  # ---- Data ------------------------------------------------------------------------------------

  def prepare_database(rows)
    begin
      connection.verify!
    rescue ActiveRecord::NoDatabaseError
      ActiveRecord::Tasks::DatabaseTasks.create(ActiveRecord::Base.connection_db_config)
    end
    return if seeded?(rows)

    started = monotonic
    ActiveRecord::Schema.verbose = false
    load Rails.root.join("db/schema.rb").to_s # force: :cascade drops and recreates every table
    seed(rows)
    connection.execute(postgresql? ? "VACUUM ANALYZE" : "ANALYZE")
    warn format("seeded %d rows per table in %.1fs", rows, monotonic - started)
  end

  def seeded?(rows)
    connection.table_exists?(:users) && User.count == rows && Post.count == rows
  end

  # Rows come from one INSERT ... SELECT per table over a generated series 1..n (bigint, so the
  # pseudo-random arithmetic below cannot overflow), with deterministic values and some NULLs.
  def seed(rows)
    authors = [ rows / 1000, 10 ].max
    insert(:authors, authors, <<~SQL)
      name, email, country, verified, followers_count, created_at, updated_at)
      SELECT 'Author ' || i, 'author' || i || '@example.com', #{pick(%w[PL DE US FR GB])},
             i % 4 = 0, (i * 7919) % 100000, #{timestamp('i')}, #{timestamp('i')}
    SQL
    insert(:users, rows, <<~SQL)
      name, email, company, status, age, score, salary, created_at, updated_at)
      SELECT 'User ' || ((i * 7919) % #{rows}), 'user' || i || '@example.com',
             CASE WHEN i % 50 = 0 THEN NULL ELSE 'Company ' || (i % 500) END,
             #{pick(%w[active inactive pending])}, 18 + (i * 7) % 60, ((i * 31) % 10000) / 100.0,
             30000 + (i * 104729) % 120000, #{timestamp('(i * 7919) % 500000')}, #{timestamp('i')}
    SQL
    insert(:posts, rows, <<~SQL)
      author_id, title, body, category, status, featured, views_count, likes_count, reading_time,
      published_at, created_at, updated_at)
      SELECT 1 + (i * 7) % #{authors}, 'Post ' || i || ' about ' || #{pick(%w[rails hotwire tailwind sql ruby])},
             'Body of post ' || i, #{pick(%w[Technology Design Business Lifestyle Travel Food Health Education])},
             #{pick(%w[published draft archived])}, i % 10 = 0, (i * 7919) % 100000, (i * 31) % 1000, 1 + i % 20,
             CASE WHEN i % 3 = 1 THEN NULL ELSE #{timestamp('(i * 104729) % 500000')} END,
             #{timestamp('i')}, #{timestamp('i')}
    SQL
    insert(:comments, [ rows / 10, 1 ].max, <<~SQL)
      post_id, author_id, body, status, flagged, likes_count, created_at, updated_at)
      SELECT 1 + (i * 13) % #{rows}, 1 + i % #{authors}, 'Comment ' || i, #{pick(%w[approved pending spam])},
             i % 20 = 0, i % 50, #{timestamp('i')}, #{timestamp('i')}
    SQL
  end

  def insert(table, count, columns_and_select)
    series = if postgresql?
      "WITH s(i) AS (SELECT generate_series(1::bigint, #{count}))"
    else
      "WITH RECURSIVE s(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM s WHERE i < #{count})"
    end
    connection.execute("#{series} INSERT INTO #{table} (#{columns_and_select} FROM s")
  end

  def pick(values)
    "CASE i % #{values.size} #{values.each_with_index.map { |v, n| "WHEN #{n} THEN '#{v}'" }.join(' ')} END"
  end

  # A point in time `minutes_expr` minutes before 2026-01-01
  def timestamp(minutes_expr)
    if postgresql?
      "TIMESTAMP '2026-01-01 00:00:00' - (#{minutes_expr}) * INTERVAL '1 minute'"
    else
      "datetime('2026-01-01 00:00:00', '-' || (#{minutes_expr}) || ' minutes')"
    end
  end

  # ---- Cases -----------------------------------------------------------------------------------

  # name => [path, params, kind]. kind decides the "did the work happen" check.
  def cases(rows)
    deep = [ rows / 200, 1 ].max # the middle of the table at 100 rows per page
    users = "/infotable/tables/users_table"
    overview = "/infotable/tables/users_overview_table"
    posts = "/infotable/tables/posts_table"
    {
      host_page: [ "/users", {}, :page ],
      first_page: [ "#{users}/data", { per_page: 100 }, :rows ],
      deep_page: [ "#{users}/data", { per_page: 100, page: deep }, :rows ],
      sort_unindexed: [ "#{users}/data", { per_page: 100, sort_column: "salary", sort_direction: "asc" }, :rows ],
      multi_sort: [ "#{users}/data", { per_page: 100, sort: "company:asc,age:desc" }, :rows ],
      search: [ "#{users}/data", { per_page: 100, search: "4242" }, :rows ],
      filter_text: [ "#{users}/data", { per_page: 100, filters: { name: { op: "contains", value: "777" } } }, :rows ],
      filter_number: [ "#{users}/data", { per_page: 100, filters: { age: { op: "gte", value: "70" } } }, :rows ],
      filter_select: [ "#{users}/data", { per_page: 100, filters: { company: { value: [ "Company 7", "Company 8" ] } } }, :rows ],
      scope_tabs_totals: [ "#{overview}/data", { per_page: 100 }, :rows ],
      scope_tabs_totals_sorted: [ "#{overview}/data", { per_page: 100, sort_column: "salary", sort_direction: "desc", page: 3 }, :rows ],
      posts_first_page: [ "#{posts}/data", { per_page: 200 }, :rows ],
      posts_next_page: [ "#{posts}/data.turbo_stream", { per_page: 200, page: 10 }, :rows ],
      posts_sort_virtual: [ "#{posts}/data", { per_page: 200, sort_column: "comments_count", sort_direction: "desc" }, :rows ],
      ids_all: [ "#{posts}/ids", {}, :ids ],
      ids_filtered: [ "#{posts}/ids", { filters: { status: { value: "draft" } } }, :ids ],
      export_users: [ "#{users}/export", {}, :csv ],
      export_posts: [ "#{posts}/export", { filters: { status: { value: "published" } } }, :csv ]
    }
  end

  # ---- Measuring -------------------------------------------------------------------------------

  def monotonic = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  def rss_kb = `ps -o rss= -p #{Process.pid}`.to_i

  # One request through Rails.application, body drained chunk by chunk (never held whole, so an
  # export's memory is the server's, not ours)
  def call(path, params)
    query = Rack::Utils.build_nested_query(params)
    env = Rack::MockRequest.env_for("https://example.com#{path}#{"?#{query}" unless query.empty?}",
      "HTTP_USER_AGENT" => "Mozilla/5.0 (Macintosh) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0 Safari/537.36",
      "HTTP_ACCEPT" => path.end_with?(".turbo_stream") ? "text/vnd.turbo-stream.html" : "text/html,application/json")
    started = monotonic
    status, _headers, body = Rails.application.call(env)
    first_byte = nil
    bytes = 0
    lines = 0
    rows = 0
    sample = +""
    body.each do |chunk|
      first_byte ||= monotonic
      bytes += chunk.bytesize
      lines += chunk.count("\n")
      rows += chunk.scan("<tr ").size
      sample << chunk if sample.bytesize < 1_000_000
    end
    body.close if body.respond_to?(:close)
    { status: status, ms: (monotonic - started) * 1000, ttfb_ms: ((first_byte || monotonic) - started) * 1000,
      bytes: bytes, lines: lines, rows: rows, sample: sample }
  end

  # Runs a case `runs` times after one warm-up run; SQL and allocations come from Rails' own
  # instrumentation, the RSS peak from sampling `ps` every 50 ms during the run.
  def measure(name, path, params, kind, runs)
    call(path, params) unless kind == :csv # warm-up: caches, prepared statements, YJIT (an export is long enough)
    samples = runs.times.map do
      sql = { count: 0, ms: 0.0 }
      actions = []
      sub_sql = ActiveSupport::Notifications.subscribe("sql.active_record") do |event|
        next if %w[SCHEMA TRANSACTION].include?(event.payload[:name]) || event.payload[:cached]

        sql[:count] += 1
        sql[:ms] += event.duration
      end
      sub_action = ActiveSupport::Notifications.subscribe("process_action.action_controller") { actions << _1 }

      GC.start
      rss_before = rss_kb
      rss_peak = rss_before
      sampler = Thread.new { loop { rss_peak = [ rss_peak, rss_kb ].max; sleep 0.05 } }
      allocated = GC.stat(:total_allocated_objects)
      result = call(path, params)
      allocated = GC.stat(:total_allocated_objects) - allocated
      sampler.kill
      ActiveSupport::Notifications.unsubscribe(sub_sql)
      ActiveSupport::Notifications.unsubscribe(sub_action)

      action = actions.last
      result.merge(sql_count: sql[:count], sql_ms: sql[:ms], allocations: allocated,
        view_ms: action&.payload&.dig(:view_runtime), rss_peak_mb: (rss_peak - rss_before) / 1024.0,
        work: work(kind, result))
    end
    summarize(name, samples)
  end

  def work(kind, result)
    case kind
    when :rows then result[:rows]
    when :page then result[:bytes]
    when :ids then JSON.parse(result[:sample])["ids"].size rescue -1
    when :csv then result[:lines] - 1 # header line
    end
  end

  def summarize(name, samples)
    times = samples.map { _1[:ms] }.sort
    last = samples.last
    {
      name: name, runs: samples.size, median_ms: times[times.size / 2], min_ms: times.first, max_ms: times.last,
      ttfb_ms: last[:ttfb_ms], errors: samples.count { _1[:status] != 200 }, work: samples.map { _1[:work] }.uniq,
      sql_count: last[:sql_count], sql_ms: last[:sql_ms], view_ms: last[:view_ms], allocations: last[:allocations],
      bytes: last[:bytes], rss_peak_mb: samples.map { _1[:rss_peak_mb] }.max
    }
  end

  def print_row(r)
    puts format("%-20s %9.1f %9.1f %9.1f %8.1f %5d %8.1f %8s %10d %8.1f %6d %s",
      r[:name], r[:median_ms], r[:min_ms], r[:max_ms], r[:ttfb_ms], r[:sql_count], r[:sql_ms],
      r[:view_ms]&.round(1) || "-", r[:allocations], r[:rss_peak_mb], r[:errors], r[:work].join("/"))
  end

  def header
    puts format("%-20s %9s %9s %9s %8s %5s %8s %8s %10s %8s %6s %s",
      "case", "median", "min", "max", "ttfb", "sql", "sql_ms", "view_ms", "allocs", "rss_mb", "errors", "work")
  end

  # Every statement the case runs, with its plan (EXPLAIN ANALYZE on PostgreSQL). An export's
  # cursor (DECLARE ... CURSOR FOR) is planned for a fast start, so it shows that plan too.
  def explain(path, params)
    statements = []
    sub = ActiveSupport::Notifications.subscribe("sql.active_record") do |event|
      payload = event.payload
      statements << payload[:sql] if payload[:sql].start_with?("SELECT", "DECLARE") && !payload[:cached] && payload[:name] != "SCHEMA"
    end
    call(path, params)
    ActiveSupport::Notifications.unsubscribe(sub)
    statements.uniq.first(5).each do |sql|
      puts "\n#{sql}"
      if sql.start_with?("DECLARE")
        puts "  -- the cursor's plan:"
        connection.select_all("EXPLAIN #{sql}").rows.each { |row| puts "  #{row.last}" }
        sql = sql[/CURSOR FOR (.*)\z/m, 1]
        puts "  -- the same query run in full:"
      end
      plan = connection.select_all(postgresql? ? "EXPLAIN (ANALYZE, BUFFERS) #{sql}" : "EXPLAIN QUERY PLAN #{sql}")
      plan.rows.each { |row| puts "  #{row.last}" }
    end
  end
end

Bench.prepare_database(options[:rows])

if options[:browser]
  require_relative "benchmark/browser"
  Bench::Browser.run(rows: options[:rows], per_page: options[:per_page], json: options[:json])
  exit
end

cases = Bench.cases(options[:rows])
if options[:explain]
  path, params, = cases.fetch(options[:explain])
  Bench.explain(path, params)
  exit
end

if options[:profile]
  begin
    require "stackprof"
  rescue LoadError
    abort "--profile needs the stackprof gem (not in our Gemfile): point BUNDLE_GEMFILE at a Gemfile with " \
          "`eval_gemfile \"#{root}/Gemfile\"` and `gem \"stackprof\"`"
  end
  path, params, = cases.fetch(options[:profile])
  started = Bench.monotonic
  Bench.call(path, params)
  repeat = (3.0 / (Bench.monotonic - started)).ceil.clamp(1, 200) # about 3 s of samples
  profile = StackProf.run(mode: :wall, interval: 1000, raw: true) { repeat.times { Bench.call(path, params) } }
  StackProf::Report.new(profile).print_text(false, 40)
  exit
end

cases = cases.slice(*options[:only]) if options[:only]
puts "InfoTable #{Infotable::VERSION} | #{Bench.connection.adapter_name} | #{options[:rows]} rows | " \
     "#{options[:runs]} runs per case | ruby #{RUBY_VERSION}#{' +YJIT' if defined?(RubyVM::YJIT) && RubyVM::YJIT.enabled?}" \
     "#{" | async queries: #{ActiveRecord.async_query_executor}" if ActiveRecord.async_query_executor}"
Bench.header
results = cases.to_h do |name, (path, params, kind)|
  result = Bench.measure(name, path, params, kind, options[:runs])
  Bench.print_row(result)
  [ name, result ]
end

if options[:json]
  File.write(options[:json], JSON.pretty_generate(
    { version: Infotable::VERSION, adapter: Bench.connection.adapter_name, rows: options[:rows], runs: options[:runs],
      git: `git -C #{root} rev-parse --short HEAD`.strip, cases: results }))
end
