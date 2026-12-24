# Infinite scroll in headless Chrome (Cuprite): loads every row of the posts table page by page and
# reports how long each append takes, how much of it is the table controller's JavaScript, and
# whether the appended rows got the user's column order, visibility, widths, pins and checkbox state.
# Started by `ruby script/benchmark.rb --browser --rows N`, which seeds N posts first.
require "capybara"
require "capybara/cuprite"

module Bench
  module Browser
    module_function

    TABLE = "posts_table".freeze

    # A user who hid a column, moved two, resized one and ticked a row before scrolling
    SCENARIOS = {
      default: {},
      customized: {
        "infotable_columns_#{TABLE}" => { "views_count" => false, "created_at" => true },
        "infotable_column_order_#{TABLE}" => %w[id author title category status featured views_count likes_count
                                               comments_count reading_time labels published_at created_at actions],
        "infotable_column_widths_#{TABLE}" => { "title" => 240 }
      }
    }.freeze

    # Wraps every method of the table controller to time it; `total` counts only the outermost
    # call, so nested calls are not counted twice. Long tasks (> 50 ms) come from the browser.
    INSTRUMENT = <<~JS.freeze
      (() => {
        const element = document.querySelector('[data-controller~="infotable--table"]')
        const controller = window.Stimulus.getControllerForElementAndIdentifier(element, "infotable--table")
        const stats = window.__bench = { methods: {}, total: 0, longtasks: [] }
        let depth = 0
        // Stimulus subclasses the controller class (target getters live there): walk the whole chain
        const methods = new Map()
        for (let proto = Object.getPrototypeOf(controller); proto && proto !== Object.prototype; proto = Object.getPrototypeOf(proto)) {
          Object.getOwnPropertyNames(proto).forEach(name => {
            const descriptor = Object.getOwnPropertyDescriptor(proto, name)
            if (name !== "constructor" && typeof descriptor.value === "function" && !methods.has(name)) methods.set(name, descriptor.value)
          })
        }
        methods.forEach((original, name) => {
          stats.methods[name] = { calls: 0, ms: 0 }
          controller[name] = function(...args) {
            const started = performance.now()
            depth++
            try { return original.apply(this, args) } finally {
              depth--
              const spent = performance.now() - started
              stats.methods[name].calls++
              stats.methods[name].ms += spent
              if (depth === 0) stats.total += spent
            }
          }
        })
        new PerformanceObserver(list => list.getEntries().forEach(e => stats.longtasks.push(e.duration))).observe({ type: "longtask" })
      })()
    JS

    # Scrolls to the bottom and resolves once new rows are in and two frames have passed (Turbo
    # rendered the stream, Stimulus connected the targets, the controller reacted)
    APPEND = <<~JS.freeze
      const done = arguments[arguments.length - 1]
      if (!document.getElementById("#{TABLE}_pagination")) return done(-1) // end of the list
      const tbody = document.getElementById("#{TABLE}_tbody")
      const before = tbody.rows.length
      const started = performance.now()
      const finish = () => requestAnimationFrame(() => requestAnimationFrame(() => done(performance.now() - started)))
      const observer = new MutationObserver(() => {
        if (tbody.rows.length > before) { observer.disconnect(); finish() }
      })
      observer.observe(tbody, { childList: true })
      const scroller = document.querySelector("##{TABLE}_content .overflow-y-auto")
      scroller.scrollTop = scroller.scrollHeight
      setTimeout(() => { observer.disconnect(); done(-1) }, 20000)
    JS

    # What the user would see wrong in the loaded rows
    CHECK = <<~JS.freeze
      (() => {
        const table = document.querySelector("##{TABLE}_content table")
        const headers = Array.from(table.querySelectorAll("thead th[data-column-name]"))
        const order = headers.map(h => h.dataset.columnName)
        const hidden = new Set(headers.filter(h => h.style.display === "none").map(h => h.dataset.columnName))
        const widths = Object.fromEntries(headers.map(h => [h.dataset.columnName, h.style.width]))
        const pinned = headers.filter(h => h.style.position === "sticky").map(h => h.dataset.columnName)
        const rows = Array.from(table.tBodies[0].rows)
        const bad = { order: 0, visibility: 0, width: 0, pinning: 0 }
        rows.forEach(row => {
          const cells = Array.from(row.querySelectorAll("td[data-column-name]"))
          if (cells.map(c => c.dataset.columnName).join() !== order.join()) bad.order++
          if (cells.some(c => hidden.has(c.dataset.columnName) !== (c.style.display === "none"))) bad.visibility++
          if (cells.some(c => c.style.width !== widths[c.dataset.columnName])) bad.width++
          if (cells.some(c => pinned.includes(c.dataset.columnName) !== (c.style.position === "sticky"))) bad.pinning++
        })
        const boxes = Array.from(table.querySelectorAll('tbody input[type="checkbox"]'))
        return { rows: rows.length, hidden: Array.from(hidden), pinned, bad,
                 checked: boxes.filter(b => b.checked).length, endReached: !document.getElementById("#{TABLE}_pagination") }
      })()
    JS

    # Hiding or showing a column in the drawer with every row loaded (the drawer stores the
    # choice, then the table applies order + visibility + pinning), five times
    TOGGLE = <<~JS.freeze
      (() => {
        const element = document.querySelector('[data-controller~="infotable--table"]')
        const controller = window.Stimulus.getControllerForElementAndIdentifier(element, "infotable--table")
        const key = "infotable_columns_#{TABLE}"
        const times = []
        for (let i = 0; i < 5; i++) {
          const visibility = JSON.parse(localStorage.getItem(key) || "{}")
          visibility.likes_count = visibility.likes_count === false
          localStorage.setItem(key, JSON.stringify(visibility))
          const started = performance.now()
          controller.applyColumnsFromDrawer({ detail: { tableName: "#{TABLE}", order: null } })
          document.body.offsetHeight // include the style/layout work the change forces
          times.push(performance.now() - started)
        }
        return times.sort((a, b) => a - b)
      })()
    JS

    def run(rows:, per_page:, json:)
      Capybara.register_driver(:bench_cuprite) do |app|
        Capybara::Cuprite::Driver.new(app, window_size: [ 1400, 1000 ], browser_options: { "no-sandbox": nil },
          timeout: 60, process_timeout: 30, js_errors: true)
      end
      Capybara.server = :puma, { Silent: true }
      session = Capybara::Session.new(:bench_cuprite, Rails.application)

      results = SCENARIOS.to_h do |name, storage|
        result = scenario(session, storage, per_page)
        print_result(name, result)
        [ name, result ]
      end
      File.write(json, JSON.pretty_generate({ version: Infotable::VERSION, rows: rows, per_page: per_page, scenarios: results })) if json
    ensure
      session&.driver&.quit
    end

    def scenario(session, storage, per_page)
      session.visit("/posts")
      session.execute_script("localStorage.clear()")
      storage.each { |key, value| session.execute_script("localStorage.setItem(#{key.to_json}, #{value.to_json.to_json})") }
      session.visit("/posts?#{TABLE}[per_page]=#{per_page}")
      session.assert_selector("##{TABLE}_tbody tr", count: per_page, wait: 30)
      session.execute_script(INSTRUMENT)
      session.find("##{TABLE}_tbody tr:first-child input[type=checkbox]").click

      appends = []
      loop do
        ms = session.evaluate_async_script(APPEND)
        break if ms.negative?

        appends << ms
      end

      stats = session.evaluate_script("window.__bench")
      check = session.evaluate_script(CHECK)
      toggle = session.evaluate_script(TOGGLE)
      longtasks = stats["longtasks"]
      {
        rows: check["rows"], appends: appends.size, append_median_ms: median(appends), append_max_ms: appends.max,
        js_total_ms: stats["total"], js_per_append_ms: stats["total"] / [ appends.size, 1 ].max,
        blocking_ms: longtasks.sum { [ _1 - 50, 0 ].max }, longest_task_ms: longtasks.max || 0,
        toggle_median_ms: median(toggle), check: check,
        methods: stats["methods"].select { _2["calls"].positive? }.sort_by { -_2["ms"] }.first(8).to_h
      }
    end

    def median(values) = values.empty? ? 0 : values.sort[values.size / 2]

    def print_result(name, r)
      puts "#{name}: #{r[:rows]} rows in #{r[:appends]} appends | append median #{r[:append_median_ms].round(1)} ms, " \
           "max #{r[:append_max_ms]&.round(1)} ms | controller JS #{r[:js_total_ms].round(1)} ms " \
           "(#{r[:js_per_append_ms].round(1)} ms/append) | blocking #{r[:blocking_ms].round} ms, longest task " \
           "#{r[:longest_task_ms].round} ms | column toggle with all rows #{r[:toggle_median_ms].round(1)} ms"
      puts "  wrong rows: #{r[:check]['bad']} | checked boxes: #{r[:check]['checked']} | hidden #{r[:check]['hidden']} pinned #{r[:check]['pinned']}"
      r[:methods].each { |method, s| puts format("  %-32s %6d calls %9.1f ms", method, s["calls"], s["ms"]) }
    end
  end
end
