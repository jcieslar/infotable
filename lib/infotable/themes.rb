module Infotable
  # The look of a table: a name and one String of Tailwind classes per slot (see Themes::SLOTS).
  # Built-in and registered themes are complete; `merge` replaces some slots and keeps the rest.
  Theme = Data.define(:name, :classes) do
    def initialize(name:, classes:)
      Themes.check_slots!(classes, complete: true)
      super(name: name.to_sym, classes: classes.transform_values { -_1 }.freeze)
    end

    def [](slot)
      classes.fetch(slot)
    end

    def merge(slot_overrides)
      slot_overrides.empty? ? self : with(classes: classes.merge(slot_overrides))
    end
  end

  # Built-in themes, the registry lookup and the slot set. This file is scanned by Tailwind
  # (app/assets/tailwind/infotable/engine.css), so every class here ends up in the host's CSS;
  # classes of a theme you register yourself must appear in your own sources.
  module Themes
    # Every element a theme styles. Layout classes (sticky headers, flex, widths) stay in the views.
    SLOTS = %i[
      container header_bar title subtitle search button
      table thead th th_bg header_padding
      row td cell_padding text_size pinned_cell footer footer_label
      scope_bar scope_tab scope_tab_active scope_count row_focus
      pagination pagination_text pagination_select page_link page_current page_nav page_nav_disabled
      editable_cell cell_editor editor_error row_edit_button
      dialog dialog_title form_label form_input button_primary
      detail_toggle detail_row detail_cell
    ].freeze

    # `row_size` on a table replaces these slots of its theme
    ROW_SIZES = {
      slim: { header_padding: "px-2 py-1", cell_padding: "px-2 py-1", text_size: "text-xs" },
      mid: { header_padding: "px-4 py-2", cell_padding: "px-4 py-2.5", text_size: "text-sm" },
      default: { header_padding: "px-6 py-3.5", cell_padding: "px-6 py-4", text_size: "text-sm" }
    }.freeze

    def self.check_slots!(slots, complete: false)
      unknown = slots.keys - SLOTS
      raise ArgumentError, "Unknown theme slot(s) #{unknown.map(&:inspect).join(', ')}. Slots: #{SLOTS.join(', ')}" if unknown.any?

      missing = complete ? SLOTS - slots.keys : []
      raise ArgumentError, "Theme is missing slot(s) #{missing.map(&:inspect).join(', ')}" if missing.any?

      not_strings = slots.reject { |_, value| value.is_a?(String) }.keys
      raise ArgumentError, "Theme slot(s) #{not_strings.map(&:inspect).join(', ')} take a String of CSS classes" if not_strings.any?
    end

    BUILT_IN = {
      # The look InfoTable always had
      default: Theme.new(name: :default, classes: {
        container: "bg-white rounded-xl shadow-sm border border-gray-200",
        header_bar: "px-4 sm:px-6 py-4 border-b border-gray-200 bg-gray-50",
        title: "text-xl font-semibold text-gray-900",
        subtitle: "mt-1 text-sm text-gray-500",
        search: "px-3 py-2 border border-gray-300 rounded-lg text-sm text-gray-700 bg-white focus:outline-none focus:ring-2 focus:ring-indigo-500",
        button: "px-4 py-2 border border-gray-300 rounded-lg text-sm font-medium text-gray-700 bg-white hover:bg-gray-50 focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-indigo-500 transition-colors",
        table: "divide-y divide-gray-200",
        thead: "bg-gray-50 border-b-2 border-gray-200",
        th: "text-xs font-medium tracking-wide text-gray-500",
        th_bg: "bg-gray-50",
        header_padding: "px-6 py-3.5",
        row: "border-t border-gray-100 first:border-t-0 hover:bg-gray-50 transition-colors duration-150",
        row_focus: "focus-visible:bg-indigo-50/70 focus-visible:outline-2 focus-visible:-outline-offset-2 focus-visible:outline-indigo-500",
        td: "text-gray-700",
        cell_padding: "px-6 py-4",
        text_size: "text-sm",
        pinned_cell: "!bg-white group-hover:!bg-gray-50 group-focus-visible:!bg-indigo-50",
        footer: "bg-white font-semibold text-gray-900 tabular-nums before:absolute before:inset-x-0 before:top-0 before:h-0.5 before:bg-gray-200",
        footer_label: "block text-[11px]/4 font-medium uppercase tracking-wide text-gray-400",
        scope_bar: "gap-1 px-4 sm:px-6 border-b border-gray-200 bg-white",
        scope_tab: "-mb-px border-b-2 border-transparent px-3 py-2.5 text-sm font-medium text-gray-500 hover:border-gray-300 hover:text-gray-700 focus:outline-none focus-visible:bg-indigo-50 transition-colors",
        scope_tab_active: "-mb-px border-b-2 border-indigo-600 px-3 py-2.5 text-sm font-semibold text-indigo-600 focus:outline-none focus-visible:bg-indigo-50",
        scope_count: "rounded-full bg-gray-100 px-2 py-0.5 text-xs font-medium tabular-nums text-gray-600 group-aria-[current=true]:bg-indigo-50 group-aria-[current=true]:text-indigo-700",
        pagination: "border-t border-gray-200 bg-white px-4 sm:px-6 py-4",
        pagination_text: "text-sm text-gray-700",
        pagination_select: "text-sm text-gray-700 border border-gray-300 rounded-lg px-2 py-1 bg-white hover:border-gray-400 transition-colors",
        page_link: "w-10 h-10 text-sm font-medium rounded-lg text-gray-700 bg-white border border-gray-300 hover:bg-gray-50 hover:border-gray-400 transition-all",
        page_current: "w-10 h-10 text-sm font-semibold rounded-lg bg-gray-200 text-gray-600 border border-gray-300",
        page_nav: "px-3 py-2 text-sm font-medium text-gray-700 bg-white border border-gray-300 rounded-lg hover:bg-gray-50 hover:border-gray-400 transition-all",
        page_nav_disabled: "px-3 py-2 text-sm font-medium text-gray-400 bg-gray-100 border border-gray-200 rounded-lg",
        editable_cell: "cursor-text hover:bg-indigo-50/60 focus:outline-2 focus:-outline-offset-2 focus:outline-indigo-500",
        cell_editor: "-mx-2 -my-1 w-[calc(100%+1rem)] rounded-md border-0 bg-white px-2 py-1 text-sm text-gray-900 shadow-sm ring-1 ring-inset ring-indigo-400 focus:outline-none focus:ring-2 focus:ring-indigo-500 aria-[invalid=true]:ring-red-500",
        editor_error: "rounded-md bg-white px-2 py-1 text-xs font-medium text-red-700 shadow-md ring-1 ring-red-200",
        row_edit_button: "rounded-md p-1 text-gray-400 hover:text-indigo-600 hover:bg-indigo-50 focus:outline-none focus:ring-2 focus:ring-indigo-500 transition-colors",
        dialog: "w-full max-w-lg rounded-xl bg-white p-6 text-gray-900 shadow-2xl ring-1 ring-gray-200 backdrop:bg-gray-900/40",
        dialog_title: "text-lg font-semibold text-gray-900",
        form_label: "text-sm font-medium text-gray-700",
        form_input: "mt-1 rounded-lg border border-gray-300 bg-white px-3 py-2 text-sm text-gray-900 focus:outline-none focus:ring-2 focus:ring-indigo-500 focus:border-indigo-500 aria-[invalid=true]:border-red-500",
        button_primary: "px-4 py-2 border border-indigo-600 rounded-lg text-sm font-medium text-white bg-indigo-600 hover:bg-indigo-700 focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-indigo-500 transition-colors",
        detail_toggle: "rounded-md p-1 text-gray-400 hover:text-indigo-600 hover:bg-indigo-50 aria-expanded:text-indigo-600 focus:outline-none focus:ring-2 focus:ring-indigo-500 transition-colors",
        detail_row: "bg-gray-50/70 border-t border-gray-100",
        detail_cell: "px-6 py-4 text-sm text-gray-700"
      }),

      # Dense data grid: small text, tight cells, hairline rules, small uppercase header, no shadow
      compact: Theme.new(name: :compact, classes: {
        container: "bg-white rounded-lg border border-gray-300",
        header_bar: "px-3 py-2 border-b border-gray-200 bg-white",
        title: "text-sm font-semibold text-gray-900",
        subtitle: "text-xs text-gray-500",
        search: "px-2.5 py-1 border border-gray-300 rounded-md text-xs text-gray-700 bg-white focus:outline-none focus:border-indigo-500 focus:ring-1 focus:ring-indigo-500",
        button: "px-2.5 py-1 border border-gray-300 rounded-md text-xs font-medium text-gray-700 bg-white hover:bg-gray-50 focus:outline-none focus:ring-1 focus:ring-indigo-500 transition-colors",
        table: "divide-y divide-gray-300",
        thead: "bg-gray-50 text-xs/4",
        th: "text-[11px]/4 font-semibold uppercase tracking-wider text-gray-500",
        th_bg: "bg-gray-50",
        header_padding: "px-3 py-1.5",
        row: "border-t border-gray-200 first:border-t-0 hover:bg-gray-50 text-xs/4",
        row_focus: "focus-visible:bg-indigo-50 focus-visible:outline-1 focus-visible:-outline-offset-1 focus-visible:outline-indigo-500",
        td: "text-gray-800 tabular-nums",
        cell_padding: "px-3 py-1",
        text_size: "text-xs/4",
        pinned_cell: "!bg-white group-hover:!bg-gray-50 group-focus-visible:!bg-indigo-50",
        footer: "bg-white font-semibold text-gray-900 tabular-nums before:absolute before:inset-x-0 before:top-0 before:h-px before:bg-gray-400",
        footer_label: "mr-1 text-[10px]/4 font-semibold uppercase tracking-wider text-gray-400",
        scope_bar: "gap-0.5 px-3 border-b border-gray-200 bg-white",
        scope_tab: "-mb-px border-b-2 border-transparent px-2 py-1 text-xs font-medium text-gray-500 hover:text-gray-900 focus:outline-none focus-visible:bg-gray-100",
        scope_tab_active: "-mb-px border-b-2 border-gray-800 px-2 py-1 text-xs font-semibold text-gray-900 focus:outline-none focus-visible:bg-gray-100",
        scope_count: "rounded bg-gray-100 px-1 text-[10px]/4 font-semibold tabular-nums text-gray-500 group-aria-[current=true]:bg-gray-800 group-aria-[current=true]:text-white",
        pagination: "border-t border-gray-200 bg-white px-3 py-1.5",
        pagination_text: "text-xs text-gray-600",
        pagination_select: "text-xs text-gray-700 border border-gray-300 rounded-md px-1.5 py-0.5 bg-white hover:border-gray-400",
        page_link: "min-w-7 h-7 px-1.5 text-xs font-medium rounded-md text-gray-700 bg-white border border-gray-300 hover:bg-gray-50",
        page_current: "min-w-7 h-7 px-1.5 text-xs font-semibold rounded-md bg-gray-800 text-white border border-gray-800",
        page_nav: "h-7 px-2 text-xs font-medium text-gray-700 bg-white border border-gray-300 rounded-md hover:bg-gray-50",
        page_nav_disabled: "h-7 px-2 text-xs font-medium text-gray-400 bg-gray-50 border border-gray-200 rounded-md",
        editable_cell: "cursor-text hover:bg-indigo-50 focus:outline-1 focus:-outline-offset-1 focus:outline-indigo-500",
        cell_editor: "-mx-1.5 -my-0.5 w-[calc(100%+0.75rem)] rounded-sm border-0 bg-white px-1.5 py-0.5 text-xs/4 text-gray-900 ring-1 ring-inset ring-indigo-500 focus:outline-none aria-[invalid=true]:ring-red-500",
        editor_error: "rounded-sm bg-white px-1.5 py-0.5 text-[11px]/4 font-medium text-red-700 shadow ring-1 ring-red-300",
        row_edit_button: "rounded p-0.5 text-gray-400 hover:text-gray-900 hover:bg-gray-100 focus:outline-none focus:ring-1 focus:ring-indigo-500",
        dialog: "w-full max-w-md rounded-lg bg-white p-4 text-gray-900 shadow-xl ring-1 ring-gray-300 backdrop:bg-gray-900/30",
        dialog_title: "text-sm font-semibold text-gray-900",
        form_label: "text-xs font-medium text-gray-600",
        form_input: "mt-0.5 rounded-md border border-gray-300 bg-white px-2 py-1 text-xs text-gray-900 focus:outline-none focus:border-indigo-500 focus:ring-1 focus:ring-indigo-500 aria-[invalid=true]:border-red-500",
        button_primary: "px-2.5 py-1 border border-gray-800 rounded-md text-xs font-medium text-white bg-gray-800 hover:bg-gray-900 focus:outline-none focus:ring-1 focus:ring-indigo-500 transition-colors",
        detail_toggle: "rounded p-0.5 text-gray-400 hover:text-gray-900 hover:bg-gray-100 aria-expanded:text-gray-900 focus:outline-none focus:ring-1 focus:ring-indigo-500",
        detail_row: "bg-gray-50 border-t border-gray-200",
        detail_cell: "px-3 py-2 text-xs/4 text-gray-800"
      }),

      # Readability first: larger text and line height, roomy cells, zebra rows instead of rules,
      # a white header with dark labels. The stripe uses :where() so a `row_class` background wins, and
      # counts table rows only (`of .infotable-row`), so an open `row_detail` row does not shift it.
      comfortable: Theme.new(name: :comfortable, classes: {
        container: "bg-white rounded-xl shadow-sm border border-gray-200",
        header_bar: "px-5 py-5 border-b border-gray-200 bg-white",
        title: "text-2xl font-semibold tracking-tight text-gray-900",
        subtitle: "mt-1.5 text-base text-gray-600",
        search: "px-4 py-2.5 border border-gray-300 rounded-lg text-base text-gray-800 bg-white focus:outline-none focus:ring-2 focus:ring-indigo-500",
        button: "px-4 py-2.5 border border-gray-300 rounded-lg text-base font-medium text-gray-800 bg-white hover:bg-gray-50 focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-indigo-500 transition-colors",
        table: "",
        thead: "bg-white border-b-2 border-gray-300",
        th: "text-sm font-semibold text-gray-900",
        th_bg: "bg-white",
        header_padding: "px-5 py-4",
        row: "[:where(&:nth-child(even_of_.infotable-row))]:bg-gray-50 hover:bg-indigo-50 transition-colors duration-150 text-base/7",
        row_focus: "focus-visible:bg-indigo-50 focus-visible:outline-2 focus-visible:-outline-offset-2 focus-visible:outline-indigo-600",
        td: "text-gray-800",
        cell_padding: "px-5 py-4",
        text_size: "text-base/7",
        pinned_cell: "!bg-white group-[:nth-child(even_of_.infotable-row)]:!bg-gray-50 group-hover:!bg-indigo-50 group-focus-visible:!bg-indigo-50",
        footer: "bg-white font-semibold text-gray-900 tabular-nums before:absolute before:inset-x-0 before:top-0 before:h-0.5 before:bg-gray-300",
        footer_label: "block text-xs/5 font-semibold uppercase tracking-wide text-gray-500",
        scope_bar: "gap-2 px-5 border-b border-gray-200 bg-white",
        scope_tab: "-mb-px border-b-2 border-transparent px-4 py-3.5 text-base font-medium text-gray-600 hover:border-gray-300 hover:text-gray-900 focus:outline-none focus-visible:bg-indigo-50 transition-colors",
        scope_tab_active: "-mb-px border-b-[3px] border-indigo-600 px-4 py-3.5 text-base font-semibold text-gray-900 focus:outline-none focus-visible:bg-indigo-50",
        scope_count: "rounded-full bg-gray-100 px-2.5 py-0.5 text-sm font-medium tabular-nums text-gray-700 group-aria-[current=true]:bg-indigo-600 group-aria-[current=true]:text-white",
        pagination: "border-t border-gray-200 bg-white px-5 py-5",
        pagination_text: "text-base text-gray-700",
        pagination_select: "text-base text-gray-800 border border-gray-300 rounded-lg px-3 py-1.5 bg-white hover:border-gray-400 transition-colors",
        page_link: "min-w-11 h-11 px-3 text-base font-medium rounded-lg text-gray-700 bg-white border border-gray-300 hover:bg-gray-50 hover:border-gray-400 transition-all",
        page_current: "min-w-11 h-11 px-3 text-base font-semibold rounded-lg bg-indigo-600 text-white border border-indigo-600",
        page_nav: "h-11 px-4 text-base font-medium text-gray-700 bg-white border border-gray-300 rounded-lg hover:bg-gray-50 hover:border-gray-400 transition-all",
        page_nav_disabled: "h-11 px-4 text-base font-medium text-gray-400 bg-gray-50 border border-gray-200 rounded-lg",
        editable_cell: "cursor-text hover:bg-indigo-100/60 focus:outline-2 focus:-outline-offset-2 focus:outline-indigo-500",
        cell_editor: "-mx-3 -my-1.5 w-[calc(100%+1.5rem)] rounded-lg border-0 bg-white px-3 py-1.5 text-base/7 text-gray-900 shadow-sm ring-1 ring-inset ring-indigo-400 focus:outline-none focus:ring-2 focus:ring-indigo-600 aria-[invalid=true]:ring-red-500",
        editor_error: "rounded-lg bg-white px-3 py-1.5 text-sm font-medium text-red-700 shadow-lg ring-1 ring-red-200",
        row_edit_button: "rounded-lg p-1.5 text-gray-500 hover:text-indigo-700 hover:bg-indigo-50 focus:outline-none focus:ring-2 focus:ring-indigo-500 transition-colors",
        dialog: "w-full max-w-xl rounded-2xl bg-white p-8 text-gray-900 shadow-2xl ring-1 ring-gray-200 backdrop:bg-gray-900/50",
        dialog_title: "text-2xl font-semibold tracking-tight text-gray-900",
        form_label: "text-base font-medium text-gray-800",
        form_input: "mt-1.5 rounded-lg border border-gray-300 bg-white px-4 py-2.5 text-base text-gray-900 focus:outline-none focus:ring-2 focus:ring-indigo-500 aria-[invalid=true]:border-red-500",
        button_primary: "px-5 py-2.5 border border-indigo-600 rounded-lg text-base font-medium text-white bg-indigo-600 hover:bg-indigo-700 focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-indigo-500 transition-colors",
        detail_toggle: "rounded-lg p-1.5 text-gray-500 hover:text-indigo-700 hover:bg-indigo-50 aria-expanded:text-indigo-700 focus:outline-none focus:ring-2 focus:ring-indigo-500 transition-colors",
        detail_row: "bg-indigo-50/40 border-y border-indigo-100",
        detail_cell: "px-5 py-5 text-base/7 text-gray-800"
      })
    }.freeze

    # What the theme switcher offers by default, from dense to roomy
    SWITCHER = %i[compact default comfortable].freeze

    # The slots the page around the frame uses (the header bar, toolbar, drawer search, dialog): the
    # theme switcher swaps them in the browser, the frame's own markup comes from the server
    CHROME_SLOTS = %i[container header_bar title subtitle search button dialog].freeze

    def self.built_in
      BUILT_IN
    end

    # A registered or built-in theme by name (Symbol or String)
    def self.fetch(name)
      key = name.to_s.to_sym
      Infotable.configuration.themes[key] || BUILT_IN[key] ||
        raise(ArgumentError, "Unknown InfoTable theme #{name.inspect}. Themes: #{names.join(', ')}")
    end

    def self.names
      (BUILT_IN.keys + Infotable.configuration.themes.keys).uniq
    end

    # A new theme: `base` with some slots replaced. Same as `config.register_theme`.
    #   Infotable::Themes.register :brand, base: :compact, th: "text-xs font-bold uppercase text-brand-700"
    def self.register(name, base: :default, **slot_overrides)
      Infotable.configuration.register_theme(name, base: base, **slot_overrides)
    end
  end
end
