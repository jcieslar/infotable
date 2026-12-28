import { Controller } from "@hotwired/stimulus"

// Innermost pinned column on each side: an inset 1px line. A border would stay behind when the
// cell sticks (collapsed borders belong to the table), a box-shadow moves with the cell
const LEFT_EDGE = 'inset -1px 0 0 0 rgba(128, 128, 128, 0.45)'
const RIGHT_EDGE = 'inset 1px 0 0 0 rgba(128, 128, 128, 0.45)'

// The table's own header cells, rows and cells, not those of a table inside a row_detail row
const HEADERS = ":scope > thead > tr > th[data-column-name]"
const ROWS = ":scope > tbody > tr, :scope > tfoot > tr"
const CELLS = ":scope > td[data-column-name]"
const BODY_CELLS = ":scope > tbody > tr > td[data-column-name], :scope > tfoot > tr > td[data-column-name]"

// Main table controller that coordinates table interactions
export default class extends Controller {
  static values = {
    name: String,
    urlState: Boolean,
    resizable: { type: Boolean, default: true },
    idsUrl: String,
    rowUrl: String
  }

  static targets = ["filterCount", "exportButton", "exportButtonText", "exportMenu", "exportNote", "selectAll", "rowCheckbox", "batchBar", "batchCount", "selectAllMatching", "batchFlash", "batchFailure", "live"]

  // Target callbacks (rowCheckboxTargetConnected) can fire before connect(), so state lives here
  initialize() {
    this.selected = new Map()
    this.allMatching = null
    this.selectionScope = null
    this.totalCount = null
    // Loaded row checkboxes and how many are ticked, counted as they come and go, so the header
    // checkbox does not scan every loaded row each time infinite scroll appends a page
    this.rowBoxCount = 0
    this.checkedRowBoxCount = 0
  }

  connect() {
    this.adoptCachedPage()

    // Apply column order from localStorage first (must be before visibility)
    this.applyColumnOrder()

    // Apply column visibility from localStorage when table loads
    this.applyColumnVisibility()

    // Remembered column widths and the drag handles
    this.applyColumnWidths()

    // Apply column pinning (sticky positioning)
    this.applyColumnPinning()

    // Update export link with current visible columns
    this.updateExportLink()
    this.observeRows()

    // Fill the search box and the filter drawer from the page URL (the server already loaded the frame with it)
    if (this.urlStateValue) this.applyUrlStateToControls()

    // `table_height :fill`: size the rows area to the window, now and on resize
    this.boundFitHeight = this.fitHeight.bind(this)
    window.addEventListener("resize", this.boundFitHeight)
    this.fitHeight()

    // Listen for turbo frame loads to reapply order and visibility
    this.boundApplyOrderAndVisibility = this.applyOrderAndVisibility.bind(this)
    this.element.addEventListener("turbo:frame-load", this.boundApplyOrderAndVisibility)

    // Listen for column visibility changes to update export link
    this.boundUpdateExportLink = this.updateExportLink.bind(this)
    this.boundApplyColumns = this.applyColumnsFromDrawer.bind(this)
    document.addEventListener("infotable:apply-columns", this.boundApplyColumns)
    document.addEventListener("infotable:columns-changed", this.boundUpdateExportLink)
    document.addEventListener("infotable:filters-changed", this.boundUpdateExportLink)

    // A click anywhere else closes the export menu
    this.boundCloseExportMenu = this.closeExportMenuOutside.bind(this)
    document.addEventListener("click", this.boundCloseExportMenu)
  }

  // Turbo's cache brings the page back with its rows, so no frame load follows. The resize handles in
  // it are copies without listeners (connect adds new ones), and the next change is not the first one.
  adoptCachedPage() {
    const frame = document.getElementById(`${this.nameValue}_content`)
    if (!frame?.hasAttribute("complete")) return

    frame.querySelectorAll("[data-resize-handle]").forEach(handle => handle.remove())
    this.handleFrameLoad({ target: frame })
  }

  disconnect() {
    this.rowObserver?.disconnect()
    this.element.removeEventListener("turbo:frame-load", this.boundApplyOrderAndVisibility)
    document.removeEventListener("infotable:columns-changed", this.boundUpdateExportLink)
    document.removeEventListener("infotable:apply-columns", this.boundApplyColumns)
    document.removeEventListener("infotable:filters-changed", this.boundUpdateExportLink)
    document.removeEventListener("click", this.boundCloseExportMenu)
    window.removeEventListener("resize", this.boundFitHeight)
    cancelAnimationFrame(this.fitFrame)
    clearTimeout(this.searchTimeout)
    clearTimeout(this.liveRefreshTimer)
  }

  // Cap the rows area (`[data-fill-height]`) so that it, plus whatever follows it in the frame
  // (pagination), ends `data-fill-offset` px above the bottom of the window. Measured from the
  // top of the page, so it does not depend on the current scroll position. min-height still wins.
  fitHeight() {
    cancelAnimationFrame(this.fitFrame)
    this.fitFrame = requestAnimationFrame(() => {
      this.element.querySelectorAll("[data-fill-height]").forEach(area => {
        let below = 0
        for (let sibling = area.nextElementSibling; sibling; sibling = sibling.nextElementSibling) {
          below += sibling.offsetHeight
        }

        const top = area.getBoundingClientRect().top + window.scrollY
        const offset = parseInt(area.dataset.fillOffset, 10) || 0
        area.style.maxHeight = `${Math.max(window.innerHeight - top - below - offset, 0)}px`
      })
    })
  }

  // Apply both order and visibility (used for turbo frame loads)
  applyOrderAndVisibility() {
    this.applyColumnOrder()
    this.applyColumnVisibility()
    this.applyColumnWidths()
    this.applyColumnPinning()
    this.observeRows()
  }

  // Rows added to a laid-out table (infinite scroll appends a page, a stream replaces a row or the
  // footer) get the column order, visibility, widths and pins of the rows already there. Only the
  // new rows are touched, so a long scrolled list does not get slower with every page.
  observeRows() {
    const table = this.columnTable()
    this.rowObserver ??= new MutationObserver(records => this.layOutAddedRows(records))
    this.rowObserver.disconnect()
    if (!table) return
    this.rowObserver.observe(table, { childList: true }) // a replaced <tfoot>
    if (table.tBodies[0]) this.rowObserver.observe(table.tBodies[0], { childList: true })
  }

  // The observer's work, also called by code that needs a row it just inserted laid out now (the
  // editor, before it focuses the saved row): taking the pending records lays each row out once
  layOutAddedRows(records = this.rowObserver?.takeRecords() || []) {
    const rows = records.flatMap(record => Array.from(record.addedNodes))
      .flatMap(node => node.nodeName === "TR" ? [node] : node.nodeName === "TFOOT" ? Array.from(node.rows) : [])
    if (rows.length > 0) this.applyColumnLayout(rows)
    if (records.length > 0) this.syncDetailRows()
  }

  // ---- Expandable rows (row_detail) -------------------------------------------
  // A row's toggle opens a detail row right below it: one cell across the visible columns with a
  // lazy turbo-frame of the row's detail URL. Closing hides it (its content stays for the next open).

  toggleDetail(event) {
    const button = event.currentTarget
    const row = button.closest("tr")
    const open = button.getAttribute("aria-expanded") !== "true"
    const detail = this.detailRowOf(row) || (open ? this.buildDetailRow(row, button) : null)
    if (!detail) return

    detail.hidden = !open
    button.setAttribute("aria-expanded", String(open))
    button.setAttribute("aria-controls", detail.id)
  }

  detailRowOf(row) {
    const next = row.nextElementSibling
    return next?.hasAttribute("data-infotable-detail") ? next : null
  }

  buildDetailRow(row, button) {
    const table = row.closest("table")
    const template = table?.parentElement.querySelector(":scope > template[data-infotable-detail-template]")
    if (!template) return null

    const detail = document.importNode(template.content.firstElementChild, true)
    detail.id = `${this.nameValue}_${row.id || `row${(this.detailCount = (this.detailCount || 0) + 1)}`}_detail`
    detail.dataset.detailFor = row.id
    detail.cells[0].colSpan = this.visibleCellCount(row)

    const frame = detail.querySelector("turbo-frame")
    frame.id = `${detail.id}_frame`
    // The frame sits inside the table's own frame: its load is not a table load
    frame.addEventListener("turbo:frame-load", event => event.stopPropagation())
    frame.addEventListener("turbo:frame-missing", event => this.detailFrameMissing(event))
    frame.setAttribute("src", button.dataset.detailUrl)
    row.after(detail)
    return detail
  }

  // The detail URL answers with its own HTML, not a <turbo-frame> of this id: show its body (an
  // error status shows the failed text instead)
  async detailFrameMissing(event) {
    const frame = event.currentTarget
    if (event.target !== frame) return // a frame inside the detail

    event.preventDefault()
    const { response } = event.detail
    if (!response.ok) {
      const message = document.createElement("p")
      message.setAttribute("role", "alert")
      message.textContent = frame.dataset.failedText
      frame.replaceChildren(message)
      return
    }
    const body = new DOMParser().parseFromString(await response.text(), "text/html").body
    frame.replaceChildren(...body.childNodes)
  }

  visibleCellCount(row) {
    return Array.from(row.cells).filter(cell => cell.style.display !== "none").length
  }

  // Detail rows follow their row: a row replaced by a save or a live update keeps its open detail
  // (and its toggle says so), a removed row takes its detail with it, and the detail spans the
  // visible columns
  syncDetailRows() {
    const details = this.columnTable()?.querySelectorAll(":scope > tbody > tr[data-infotable-detail]") || []
    details.forEach(detail => {
      const row = detail.dataset.detailFor ? this.ownRow(detail.dataset.detailFor) : detail.previousElementSibling
      if (!row) return detail.remove()

      if (row.nextElementSibling !== detail) row.after(detail)
      detail.cells[0].colSpan = this.visibleCellCount(row)
      const toggle = row.querySelector(":scope > td > button[data-detail-url]")
      toggle?.setAttribute("aria-expanded", String(!detail.hidden))
      toggle?.setAttribute("aria-controls", detail.id)
    })
  }

  // The table's own row with this dom id (another table on the page may show the same record)
  ownRow(id) {
    return this.columnTable()?.tBodies[0]?.querySelector(`:scope > tr.infotable-row[id="${CSS.escape(id)}"]`) || null
  }

  // ---- Live updates (live_updates) ---------------------------------------------
  // A broadcast appends a signal to the table's wrapper (Infotable::LiveUpdates): which row changed,
  // never its data. The row is read again through the engine, with this user's authorize, query
  // and theme.

  liveTargetConnected(signal) {
    const { liveAction, liveRow, liveId } = signal.dataset
    signal.remove()

    if (liveAction === "update") this.refreshRow(liveRow, liveId)
    else if (liveAction === "remove") this.removeRow(liveRow)
    else if (liveAction === "refresh") this.refreshRows()
  }

  // A row on this page re-rendered (rows#show); one the table's query no longer has (404) goes away.
  // A row with an open editor is left alone: its save re-renders it.
  async refreshRow(domId, id) {
    if (!this.ownRow(domId) || !this.rowUrlValue) return

    const url = new URL(this.rowUrlValue.replace("__ID__", encodeURIComponent(id)), window.location.href)
    const frame = document.getElementById(`${this.nameValue}_content`)
    const theme = frame?.src && new URL(frame.src, window.location.href).searchParams.get("theme")
    if (theme) url.searchParams.set("theme", theme)

    let response
    try {
      response = await fetch(url, { headers: { Accept: "text/html" }, credentials: "same-origin" })
    } catch (error) {
      return console.warn("Could not reload a live row", error)
    }
    if (response.status === 404) return this.removeRow(domId)

    const template = document.createElement("template")
    template.innerHTML = response.ok ? await response.text() : ""
    const fresh = template.content.querySelector("tr")
    const row = this.ownRow(domId)
    if (!fresh || !row || row.querySelector("[data-editing]")) return

    const focused = row.contains(document.activeElement)
    row.replaceWith(fresh)
    this.layOutAddedRows() // the user's column layout, and the row's open detail, before anyone sees it
    fresh.dispatchEvent(new CustomEvent("infotable:row-updated", { bubbles: true, detail: { id: fresh.id, recordId: id, table: this.nameValue } }))
    if (focused) fresh.focus({ preventScroll: true })
  }

  removeRow(domId) {
    const row = this.ownRow(domId)
    if (!row) return

    const neighbour = this.siblingRow(row, true) || this.siblingRow(row, false)
    const focused = row.contains(document.activeElement)
    const keyboard = this.application.getControllerForElementAndIdentifier(this.element, "infotable--keyboard")
    const current = keyboard?.current === row

    row.remove()
    this.layOutAddedRows()
    if (neighbour?.isConnected && (focused || current)) focused ? keyboard?.focus(neighbour) : keyboard?.makeCurrent(neighbour)
  }

  // The next (or previous) row of the table, past detail rows
  siblingRow(row, forward) {
    let next = forward ? row.nextElementSibling : row.previousElementSibling
    while (next && !next.classList.contains("infotable-row")) next = forward ? next.nextElementSibling : next.previousElementSibling
    return next
  }

  // broadcast_refresh: the rows load again with the user's search, filters, sort and page. Signals
  // close together reload once; an open editor holds the reload until it closes.
  refreshRows() {
    clearTimeout(this.liveRefreshTimer)
    this.liveRefreshTimer = setTimeout(() => {
      if (this.element.querySelector("[data-editing], dialog[open]")) return this.refreshRows()
      this.refresh()
    }, 300)
  }

  applyColumnLayout(rows) {
    this.applyColumnOrder(null, rows)
    this.applyColumnVisibility(rows)
    this.applyColumnWidths(rows)
    this.applyColumnPinning(rows)
  }

  // Handle turbo frame load
  handleFrameLoad(event) {
    this.fitHeight()
    this.updateFilterCount(event.target)
    // rows matching the current filters, when the server knows it (not with countless pagination)
    // (a nested frame, e.g. the infinite-scroll "next page" one, carries no count: keep the last one)
    if (event.target.id === `${this.nameValue}_content`) {
      const total = parseInt(event.target.querySelector("[data-total-count]")?.dataset.totalCount, 10)
      this.totalCount = Number.isFinite(total) ? total : null
      this.showExportNote(null)
    }
    this.syncSelectionScope(event.target)
    if (this.urlStateValue && event.target.id === `${this.nameValue}_content`) this.syncUrl(event.target)
  }

  // Reload the current page of rows (rail toolbar's refresh button)
  refresh() {
    document.getElementById(`${this.nameValue}_content`)?.reload()
  }

  // Badge on the rail's filter button: number of columns with an active filter
  updateFilterCount(frame) {
    if (!this.hasFilterCountTarget || !frame?.src) return

    const params = new URL(frame.src, window.location.href).searchParams
    const columns = new Set()
    for (const [key, value] of params) {
      const match = key.match(/^filters\[([^\]]+)\]/)
      if (match && value !== "") columns.add(match[1])
    }

    this.filterCountTarget.textContent = columns.size
    this.filterCountTarget.classList.toggle("hidden", columns.size === 0)
  }

  // ---- Table state in the address bar ---------------------------------------
  // The frame URL (`/infotable/tables/users_table/data?filters[..]&sort=..&page=2`) is mirrored in the
  // page URL as `?users_table[filters][..]=..&users_table[page]=2`, one namespace per table. The
  // server reads it back when it renders the page (infotable_initial_state). Back/forward go through
  // Turbo's normal history handling, which re-renders the page from that URL.

  // "filters[name][op]" -> "users_table[filters][name][op]"
  toUrlKey(key) {
    const [, head, rest] = key.match(/^([^\[]+)(.*)$/)
    return `${this.nameValue}[${head}]${rest}`
  }

  // "users_table[filters][name][op]" -> "filters[name][op]" (nil when it belongs to another table)
  fromUrlKey(key) {
    const prefix = `${this.nameValue}[`
    if (!key.startsWith(prefix)) return null
    const [, head, rest] = key.slice(this.nameValue.length).match(/^\[([^\]]*)\](.*)$/) || []
    return head ? head + rest : null
  }

  // This table's state from the page URL, as plain frame params
  urlStateParams() {
    const state = new URLSearchParams()
    for (const [key, value] of new URLSearchParams(window.location.search)) {
      const inner = this.fromUrlKey(key)
      if (inner) state.append(inner, value)
    }
    return state
  }

  syncUrl(frame) {
    if (!frame.src) return

    const next = new URL(window.location.href)
    for (const key of Array.from(next.searchParams.keys())) {
      if (key.startsWith(`${this.nameValue}[`)) next.searchParams.delete(key)
    }

    const framePath = new URL(frame.src, window.location.href)
    for (const [key, value] of framePath.searchParams) {
      if (value === "" || key === "format" || key === "table_name" || key === "theme") continue
      if (key === "page" && value === "1") continue
      next.searchParams.append(this.toUrlKey(key), value)
    }

    if (next.search === window.location.search) {
      this.urlStateStarted = true
      return
    }

    if (this.leavingPage()) return

    // The first change on a fresh page replaces the entry, later ones add entries for Back
    this.changeAddress(next, { add: this.urlStateStarted })
    this.urlStateStarted = true
  }

  // The address already belongs to another page (Back, or a link whose page is about to render), while this one
  // is still on screen. Rows that arrive now must not change it.
  leavingPage() {
    const visit = window.Turbo?.session?.navigator?.currentVisit
    return Boolean(visit && visit.state === "started" && visit.historyChanged)
  }

  // Through Turbo's own history, which numbers the entries and keeps the scroll position of each. The page on
  // screen now belongs to the new address: without telling Turbo it would cache these rows under the old one.
  // A page that came from the cache is still in it, not a copy, so its old address would show these rows too.
  changeAddress(url, { add }) {
    const session = window.Turbo?.session
    if (!session?.history) {
      add ? window.history.pushState({}, "", url) : window.history.replaceState(window.history.state, "", url)
      return
    }

    add ? session.history.push(url) : session.history.replace(url, session.history.restorationIdentifier)
    session.view.lastRenderedLocation = url
    session.cache.clear()
  }

  applyUrlStateToControls() {
    const state = this.urlStateParams()
    if (state.size === 0) return

    const search = this.element.querySelector('input[name="search"]')
    if (search && state.has("search")) search.value = state.get("search")

    const form = this.element.querySelector(`#filter-form-${CSS.escape(this.nameValue)}`)
    if (!form) return

    const names = new Set(Array.from(state.keys()).filter(key => key.startsWith("filters[")))
    names.forEach(name => {
      const values = state.getAll(name)
      // Links from before 1.9 carry a multi-select as filters[name][] (now filters[name][value][])
      const controlName = /^filters\[[^\]]+\]\[\]$/.test(name) ? name.replace(/\[\]$/, "[value][]") : name
      form.querySelectorAll(`[name="${CSS.escape(controlName)}"]`).forEach(control => {
        if (control.tagName === "SELECT" && control.multiple) {
          Array.from(control.options).forEach(option => { option.selected = values.includes(option.value) })
        } else if (control.type === "checkbox" || control.type === "radio") {
          control.checked = values.includes(control.value)
        } else {
          control.value = values[0]
        }
      })
    })

    // Hide the value box for operators such as "is empty"
    // (the drawer controller may not be connected yet, so look it up on the next tick)
    setTimeout(() => {
      this.application.getControllerForElementAndIdentifier(this.element, "infotable--drawer")?.syncFilterOps()
    }, 0)
  }

  // ---- Batch selection ------------------------------------------------------
  // The selection survives page changes and infinite scroll. It is cleared when
  // the rows it refers to change meaning: a different search, filter or sort.
  //
  // It is the rows the user ticked (`selected`: id => the names of the batch actions with an `if:`
  // that apply to the row, read from its checkbox), or after "select all N matching" every row
  // matching the table's state except the ones unticked since (`allMatching.except`). No ids are
  // collected for "all matching": a `handler:` action sends the state and the server finds the rows.

  syncSelectionScope(frame) {
    if (!frame?.src) return

    const params = new URL(frame.src, window.location.href).searchParams
    params.delete("page")
    params.delete("per_page")
    params.delete("format")
    params.delete("theme")
    params.sort()
    const scope = params.toString()

    if (this.selectionScope !== null && scope !== this.selectionScope) this.clearSelection()
    this.selectionScope = scope
  }

  // Fires for rows added later (next page, infinite scroll) so they pick up the selection
  rowCheckboxTargetConnected(checkbox) {
    checkbox.checked = this.isSelected(checkbox.value)
    // A row rendered again (after an edit) says which actions apply to it now
    if (checkbox.checked && !this.allMatching) this.selected.set(checkbox.value, this.rowActions(checkbox))
    this.rowBoxCount++
    if (checkbox.checked) this.checkedRowBoxCount++
    this.scheduleRenderSelection()
  }

  rowCheckboxTargetDisconnected(checkbox) {
    this.rowBoxCount--
    if (checkbox.checked) this.checkedRowBoxCount--
    this.scheduleRenderSelection()
  }

  // A page connects up to 500 checkboxes at once: render the selection once for all of them
  scheduleRenderSelection() {
    if (this.renderScheduled) return
    this.renderScheduled = true
    queueMicrotask(() => {
      this.renderScheduled = false
      this.renderSelection()
    })
  }

  toggleRow(event) {
    const checkbox = event.currentTarget
    this.select(checkbox, checkbox.checked)
    this.checkedRowBoxCount += checkbox.checked ? 1 : -1
    this.selectionCount() === 0 ? this.clearSelection() : this.renderSelection()
  }

  // The header checkbox: every loaded row. Unticking it with every matching row selected clears all.
  toggleAll(event) {
    const checked = event.currentTarget.checked
    if (!checked && this.allMatching) return this.clearSelection()

    this.rowCheckboxTargets.forEach(checkbox => {
      checkbox.checked = checked
      this.select(checkbox, checked)
    })
    this.checkedRowBoxCount = checked ? this.rowBoxCount : 0
    this.renderSelection()
  }

  select(checkbox, checked) {
    const id = checkbox.value
    if (this.allMatching) {
      checked ? this.allMatching.except.delete(id) : this.allMatching.except.add(id)
    } else {
      checked ? this.selected.set(id, this.rowActions(checkbox)) : this.selected.delete(id)
    }
  }

  // The names of the batch actions with an `if:` that apply to the row (null: the table has none)
  rowActions(checkbox) {
    const names = checkbox.dataset.batchActions
    return names === undefined ? null : names.split(" ").filter(Boolean)
  }

  isSelected(id) {
    return this.allMatching ? !this.allMatching.except.has(id) : this.selected.has(id)
  }

  selectionCount() {
    return this.allMatching ? Math.max((this.totalCount ?? 0) - this.allMatching.except.size, 0) : this.selected.size
  }

  clearSelection() {
    this.selected.clear()
    this.allMatching = null
    this.rowCheckboxTargets.forEach(checkbox => { checkbox.checked = false })
    this.checkedRowBoxCount = 0
    this.renderSelection()
  }

  // The first element with this target. Stimulus' own lookup (this.batchBarTarget) collects every
  // match in the controller first: 5 ms a call with 5000 rows loaded, against microseconds here.
  firstTarget(name) {
    return this.element.querySelector(`[data-${this.identifier}-target~="${name}"]`)
  }

  renderSelection() {
    const count = this.selectionCount()

    const batchBar = this.firstTarget("batchBar")
    if (batchBar) {
      batchBar.classList.toggle("hidden", count === 0)
      batchBar.classList.toggle("flex", count > 0)
      this.renderBatchButtons(batchBar, count)
    }
    const batchCount = this.firstTarget("batchCount")
    if (batchCount) {
      batchCount.textContent = batchCount.dataset.template.replace("__COUNT__", count)
    }
    let allOnPageChecked = false
    const selectAll = this.firstTarget("selectAll")
    if (selectAll) {
      const boxes = this.rowBoxCount
      const checkedOnPage = this.checkedRowBoxCount
      allOnPageChecked = boxes > 0 && checkedOnPage === boxes
      selectAll.checked = allOnPageChecked
      selectAll.indeterminate = checkedOnPage > 0 && checkedOnPage < boxes
    }

    // Offer "select all N matching" once every loaded row is ticked and more rows match
    const selectAllMatching = this.firstTarget("selectAllMatching")
    if (selectAllMatching) {
      const offer = !this.allMatching && allOnPageChecked && this.totalCount !== null && this.totalCount > count
      selectAllMatching.hidden = !offer
      if (offer) {
        selectAllMatching.textContent = selectAllMatching.dataset.template.replace("__COUNT__", this.totalCount)
      }
    }

    // ids: the ticked rows (none with every matching row selected: `all` is true, `count` says how many)
    this.element.dispatchEvent(new CustomEvent("infotable:selection-changed", {
      bubbles: true,
      detail: { table: this.nameValue, ids: Array.from(this.selected.keys()), all: this.allMatching !== null, count }
    }))
  }

  // A button of an action with an `if:` says how many selected rows it applies to ("2 of 5"), and
  // is disabled when it applies to none. With every matching row selected only the server knows.
  renderBatchButtons(batchBar, count) {
    batchBar.querySelectorAll("button[data-batch-conditional]").forEach(button => {
      const applies = this.appliesTo(button.dataset)
      button.disabled = applies === 0
      button.title = applies === 0 ? batchBar.dataset.appliesNone : ""
      const badge = button.querySelector("[data-batch-applies]")
      if (!badge) return
      badge.hidden = applies === null || applies === count
      badge.textContent = batchBar.dataset.appliesTemplate.replace("__COUNT__", applies).replace("__TOTAL__", count)
    })
  }

  // How many selected rows an action applies to (null: unknown, every matching row is selected)
  appliesTo(action) {
    if (!action.batchConditional) return this.selectionCount()
    if (this.allMatching) return null

    return this.applicableIds(action).length
  }

  applicableIds(action) {
    const ids = []
    for (const [id, names] of this.selected) {
      if (!action.batchConditional || names?.includes(action.batchName)) ids.push(id)
    }
    return ids
  }

  // Every row matching the table's state, without collecting their ids
  selectAllMatching() {
    if (this.totalCount === null) return

    this.selected.clear()
    this.allMatching = { except: new Set() }
    this.rowCheckboxTargets.forEach(checkbox => { checkbox.checked = true })
    this.checkedRowBoxCount = this.rowBoxCount
    this.renderSelection()
  }

  // A button of the batch bar: the action's dialog when it has fields, else its confirm, then send
  runBatchAction(event) {
    const action = event.currentTarget.dataset
    const count = this.appliesTo(action) ?? this.selectionCount()
    if (count === 0 || this.batchRunning) return

    if (action.batchDialog) return this.openBatchDialog(action, count)
    if (action.batchConfirm && !window.confirm(action.batchConfirm.replace("%{count}", count))) return
    this.sendBatch(action)
  }

  openBatchDialog(action, count) {
    const dialog = document.getElementById(action.batchDialog)
    if (!dialog) return

    dialog.querySelector("form").reset()
    dialog.querySelector('[role="alert"]')?.replaceChildren()
    const confirm = dialog.querySelector("[data-batch-confirm-text]")
    if (confirm) confirm.textContent = confirm.dataset.template.replace("%{count}", count)
    this.dialogAction = action
    dialog.showModal()
  }

  // The dialog's form passed the browser's checks (required): send its values with the selection
  submitBatchDialog(event) {
    event.preventDefault() // Turbo leaves a prevented submission alone
    if (this.batchRunning || !this.dialogAction) return

    const form = event.currentTarget
    this.sendBatch(this.dialogAction, Object.fromEntries(new FormData(form)), form.closest("dialog"))
  }

  closeBatchDialog(event) {
    event.currentTarget.closest("dialog")?.close()
  }

  dismissBatchFlash() {
    this.firstTarget("batchFlash")?.replaceChildren()
  }

  // Sends the selection to the action as a JSON body: any number of ids (form fields stop at Rack's
  // 4096 params). A `handler:` action gets the table's state in its query string and, for every
  // matching row, no ids at all; it answers with a Turbo Stream (message and table reload). A `url:`
  // action gets ids (and fields), like before; a GET one is a visit with ids[] in the URL.
  async sendBatch(action, fields = null, dialog = null) {
    const handled = action.batchHandled === "true"
    this.dismissBatchFlash()

    let body
    if (handled) {
      body = this.allMatching ? { all: true, except: Array.from(this.allMatching.except) } : { ids: Array.from(this.selected.keys()) }
    } else {
      const ids = this.allMatching ? await this.fetchMatchingIds(action, dialog) : this.applicableIds(action)
      if (!ids) return
      body = { ids }
    }
    if (fields) body.fields = fields

    const method = (action.batchMethod || "post").toLowerCase()
    const url = new URL(action.batchUrl, window.location.href)
    if (method === "get") return this.visitBatch(url, body)
    if (handled) this.frameParams().forEach((value, key) => url.searchParams.append(key, value))

    this.batchRunning = true
    this.submitJson(url, method, body, ({ success, fetchResponse }) => {
      this.batchRunning = false
      if (success) {
        dialog?.close()
        this.clearSelection()
      } else if (handled && !fetchResponse?.contentType?.startsWith("text/vnd.turbo-stream.html")) {
        this.showBatchMessage(null, dialog) // a 403 or a crash: no message of the server's
      }
    })
  }

  // The content frame's params: the table's scope, filters, search, sort, page and theme
  frameParams() {
    const frame = document.getElementById(`${this.nameValue}_content`)
    const src = frame && (frame.src || frame.getAttribute("src"))
    const params = src ? new URL(src, window.location.href).searchParams : new URLSearchParams()
    params.delete("format")
    return params
  }

  // The ids of every matching row (less the unticked ones) for a `url:` action, only the rows its
  // `if:` accepts. The server sends at most max_select_all; sending fewer is the user's to accept.
  async fetchMatchingIds(action, dialog) {
    const params = this.frameParams()
    ;["page", "per_page"].forEach(key => params.delete(key))
    if (action.batchConditional) params.set("batch_action", action.batchName)

    const batchBar = this.firstTarget("batchBar")
    try {
      const response = await fetch(`${this.idsUrlValue}?${params}`, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (!response.ok) throw new Error(`HTTP ${response.status}`)
      const { ids, truncated } = await response.json()

      const except = this.allMatching?.except ?? new Set()
      const picked = ids.map(String).filter(id => !except.has(id))
      if (picked.length === 0) {
        this.showBatchMessage(batchBar.dataset.appliesNone, dialog)
        return null
      }
      const question = batchBar.dataset.sendFirstTemplate.replace("__MAX__", picked.length).replace("__COUNT__", this.selectionCount())
      return truncated && !window.confirm(question) ? null : picked
    } catch (e) {
      console.warn("Could not collect the matching rows", e)
      this.showBatchMessage(null, dialog)
      return null
    }
  }

  visitBatch(url, { ids, fields }) {
    ids.forEach(id => url.searchParams.append("ids[]", id))
    Object.entries(fields || {}).forEach(([name, value]) => url.searchParams.append(`fields[${name}]`, value))
    window.Turbo ? window.Turbo.visit(url.toString()) : window.location.assign(url.toString())
  }

  // A hidden form that Turbo submits with `body` as JSON in place of its fields, so Turbo handles
  // the answer like any form's: it follows a redirect and renders a Turbo Stream. Other verbs go as
  // a POST with X-HTTP-Method-Override (what Rails' _method field does), so a redirect stays a GET.
  // The form stays in the page until Turbo is done: a Turbo Stream answer is rendered only when the
  // request's events reach the document.
  submitJson(url, method, body, done) {
    const form = document.createElement("form")
    form.method = "post"
    form.action = url.toString()
    form.hidden = true
    form.dataset.turbo = "true"
    form.addEventListener("turbo:before-fetch-request", event => {
      const { fetchOptions } = event.detail
      fetchOptions.body = JSON.stringify(body)
      fetchOptions.headers["Content-Type"] = "application/json"
      if (method !== "post") fetchOptions.headers["X-HTTP-Method-Override"] = method.toUpperCase()
    })
    form.addEventListener("turbo:submit-end", event => {
      form.remove()
      done(event.detail)
    })
    document.body.appendChild(form)
    form.requestSubmit()
  }

  // A message of the browser's own (the request failed, nothing to send): in the open dialog, else
  // above the table. Without a text, the failure message.
  showBatchMessage(text, dialog = null) {
    const template = this.firstTarget("batchFailure")
    text ??= template?.dataset.text
    const error = dialog?.open && dialog.querySelector('[role="alert"]')
    if (error) {
      error.textContent = text
      return
    }

    const flash = this.firstTarget("batchFlash")
    if (!flash || !template) return
    const message = template.content.cloneNode(true)
    message.querySelector("p").textContent = text
    flash.replaceChildren(message)
  }

  // Shift+click on a sortable header adds/toggles the column in the multi-sort list
  // (sort=name:asc,age:desc). A plain click keeps the link's single-column behaviour.
  sortClick(event) {
    if (!event.shiftKey) return

    event.preventDefault()
    const column = event.currentTarget.dataset.sortColumn
    const frame = document.getElementById(`${this.nameValue}_content`)
    if (!frame || !column) return

    const url = new URL(frame.src || frame.getAttribute("src"), window.location.href)
    const params = url.searchParams

    let sorts = (params.get("sort") || "").split(",").filter(Boolean).map(item => item.split(":"))
    if (sorts.length === 0 && params.get("sort_column")) {
      sorts = [[params.get("sort_column"), params.get("sort_direction") || "asc"]]
    }

    const existing = sorts.find(([name]) => name === column)
    if (existing) {
      existing[1] = existing[1] === "asc" ? "desc" : "asc"
    } else {
      sorts.push([column, "asc"])
    }

    params.delete("sort_column")
    params.delete("sort_direction")
    params.set("sort", sorts.slice(0, 3).map(([name, dir]) => `${name}:${dir}`).join(","))
    params.set("page", "1")
    frame.src = url.toString()
  }

  // Debounced global search: reload the frame with ?search=, keeping sort/filters
  search(event) {
    clearTimeout(this.searchTimeout)
    const value = event.currentTarget.value.trim()

    this.searchTimeout = setTimeout(() => this.applySearch(value), 300)
  }

  applySearch(value) {
    const frame = document.getElementById(`${this.nameValue}_content`)
    if (!frame) return

    const url = new URL(frame.src || frame.getAttribute("src"), window.location.href)
    if (value) {
      url.searchParams.set("search", value)
    } else {
      url.searchParams.delete("search")
    }
    url.searchParams.set("page", "1")
    frame.src = url.toString()

    // Export link follows the frame's params
    frame.addEventListener("turbo:frame-load", () => this.updateExportLink(), { once: true })
  }

  // The "x" on the search chip
  clearSearch() {
    clearTimeout(this.searchTimeout)
    const input = this.element.querySelector('input[name="search"]')
    if (input) input.value = ""
    this.applySearch("")
  }

  // "Clear all filters" (chips bar and empty state): search and every filter, sort and per-page stay
  clearAllFilters() {
    clearTimeout(this.searchTimeout)
    const input = this.element.querySelector('input[name="search"]')
    if (input) input.value = ""
    this.application.getControllerForElementAndIdentifier(this.element, "infotable--drawer")?.resetFilterInputs()

    const frame = document.getElementById(`${this.nameValue}_content`)
    if (!frame) return

    const url = new URL(frame.src || frame.getAttribute("src"), window.location.href)
    Array.from(url.searchParams.keys()).forEach(key => {
      if (key === "search" || key.startsWith("filters[")) url.searchParams.delete(key)
    })
    url.searchParams.set("page", "1")
    frame.src = url.toString()
    frame.addEventListener("turbo:frame-load", () => this.updateExportLink(), { once: true })
  }

  // Handle per-page change
  changePerPage(event) {
    const select = event.currentTarget
    const perPage = select.value
    const tableName = select.dataset.tableName

    // Build new URL with updated per_page parameter (keeps sort and filters)
    const params = new URLSearchParams(select.dataset.currentQuery || '')
    params.set('per_page', perPage)
    params.set('page', '1') // Reset to first page when changing per_page

    // Get the table frame and update its src
    const tableFrame = document.getElementById(`${tableName}_content`)
    if (tableFrame) {
      const baseUrl = tableFrame.src.split('?')[0]
      tableFrame.src = `${baseUrl}?${params.toString()}`
    }
  }

  // The columns drawer changed order, visibility or pinning (it stored them in localStorage)
  applyColumnsFromDrawer(event) {
    const { tableName, order } = event.detail
    if (tableName !== this.nameValue) return

    this.applyColumnOrder(order)
    this.applyColumnVisibility()
    this.applyColumnPinning()
    this.syncDetailRows()
  }

  // Apply column order: the given one, else the one in localStorage. With `onlyRows`, the header
  // is already in order and only those rows are arranged.
  applyColumnOrder(explicitOrder = null, onlyRows = null) {
    const tableName = this.nameValue
    const orderKey = `infotable_column_order_${tableName}`

    try {
      // Try to find table in the wrapper or in turbo-frame
      let table = this.element.querySelector("table")
      if (!table) {
        const turboFrame = document.getElementById(`${tableName}_content`)
        if (turboFrame) {
          table = turboFrame.querySelector("table")
        }
      }

      if (!table) {
        return
      }

      const headerRow = table.querySelector(":scope > thead > tr")
      if (!headerRow) return

      const headers = Array.from(headerRow.querySelectorAll("th[data-column-name]"))
      if (headers.length === 0) return

      // Get default schema from current DOM order
      const defaultSchema = headers.map(h => h.dataset.columnName)

      // Load stored order from localStorage
      const storedOrder = explicitOrder || this.loadColumnOrder(tableName)
      if (!storedOrder) return

      // Validate stored order against default schema
      if (!explicitOrder && !this.isSchemaValid(storedOrder, defaultSchema)) {
        console.warn(`Schema mismatch for table ${tableName}, clearing stored order`)
        this.clearColumnOrder(tableName)
        return
      }

      // Apply the order
      const headerMap = new Map()
      headers.forEach(header => {
        headerMap.set(header.dataset.columnName, header)
      })

      // Reorder headers
      if (!onlyRows) {
        storedOrder.forEach(columnName => {
          const header = headerMap.get(columnName)
          if (header) {
            headerRow.appendChild(header)
          }
        })
      }

      // Reorder cells in each row (the footer's too)
      const rows = onlyRows || table.querySelectorAll(ROWS)
      rows.forEach(row => {
        const cells = Array.from(row.querySelectorAll(CELLS))
        const cellMap = new Map()

        cells.forEach(cell => {
          cellMap.set(cell.dataset.columnName, cell)
        })

        // Moving a cell makes the browser restyle the row: leave rows that are already in order
        const target = storedOrder.filter(columnName => cellMap.has(columnName))
        if (target.length === cells.length && target.every((columnName, i) => cells[i].dataset.columnName === columnName)) return

        storedOrder.forEach(columnName => {
          const cell = cellMap.get(columnName)
          if (cell) {
            row.appendChild(cell)
          }
        })
      })
    } catch (e) {
      console.warn("Failed to apply column order", e)
    }
  }

  // Load column order from localStorage
  loadColumnOrder(tableName) {
    const key = `infotable_column_order_${tableName}`
    try {
      const stored = localStorage.getItem(key)
      return stored ? JSON.parse(stored) : null
    } catch (e) {
      console.warn("Failed to parse column order from localStorage", e)
      return null
    }
  }

  // Validate schema
  isSchemaValid(storedOrder, defaultSchema) {
    if (storedOrder.length !== defaultSchema.length) {
      return false
    }

    const storedSet = new Set(storedOrder)
    const defaultSet = new Set(defaultSchema)

    if (storedSet.size !== defaultSet.size) {
      return false
    }

    for (const col of storedOrder) {
      if (!defaultSet.has(col)) {
        return false
      }
    }

    return true
  }

  // Clear column order
  clearColumnOrder(tableName) {
    const key = `infotable_column_order_${tableName}`
    localStorage.removeItem(key)
  }

  // Apply column visibility from localStorage or use defaults (to `onlyRows` alone when given)
  applyColumnVisibility(onlyRows = null) {
    const tableName = this.nameValue
    const key = `infotable_columns_${tableName}`

    try {
      // Try to find table in the wrapper or in turbo-frame
      let table = this.element.querySelector("table")
      if (!table) {
        // Table might be inside turbo-frame
        const turboFrame = document.getElementById(`${tableName}_content`)
        if (turboFrame) {
          table = turboFrame.querySelector("table")
        }
      }

      // Nothing to do before the first rows load and when there are none
      if (!table) return

      const headers = table.querySelectorAll(HEADERS)

      if (headers.length === 0) {
        console.warn(`No column headers found for table: ${tableName}`)
        return
      }

      // Get saved preferences from localStorage
      let visibility = null
      const stored = localStorage.getItem(key)
      if (stored) {
        visibility = JSON.parse(stored)
      }

      const shown = new Map()
      headers.forEach((header) => {
        const columnName = header.dataset.columnName
        const saved = visibility && Object.prototype.hasOwnProperty.call(visibility, columnName)
        const shouldShow = saved ? visibility[columnName] : header.dataset.defaultVisible === "true"
        shown.set(columnName, shouldShow)
        if (!onlyRows) header.style.display = shouldShow ? "" : "none"
      })

      // One pass over the cells: hide/show each by its column
      const cells = onlyRows ? onlyRows.flatMap(row => Array.from(row.querySelectorAll(CELLS))) : table.querySelectorAll(BODY_CELLS)
      cells.forEach(cell => {
        if (shown.has(cell.dataset.columnName)) cell.style.display = shown.get(cell.dataset.columnName) ? "" : "none"
      })
    } catch (e) {
      console.warn("Failed to apply column visibility", e)
    }

    // Update export link after applying visibility
    if (!onlyRows) this.updateExportLink()
  }

  // Point the export links (one per format) at the current visible columns and filters
  updateExportLink() {
    const tableName = this.nameValue
    const exportLinks = this.element.querySelectorAll("a[data-export-format]")

    if (exportLinks.length === 0) return

    // Get current visible columns from localStorage
    const key = `infotable_columns_${tableName}`
    let visibility = {}
    try {
      const stored = localStorage.getItem(key)
      if (stored) {
        visibility = JSON.parse(stored)
      }
    } catch (e) {
      console.warn("Failed to parse column visibility from localStorage", e)
    }

    // Get all columns and determine which are visible
    // Try to find table in wrapper or turbo-frame
    let table = this.element.querySelector("table")
    if (!table) {
      const turboFrame = document.getElementById(`${tableName}_content`)
      if (turboFrame) {
        table = turboFrame.querySelector("table")
      }
    }

    if (!table) {
      // If table not found yet, use default visible columns from table class definition
      // We'll need to get this from the initial link or use all columns
      return
    }

    const headers = table.querySelectorAll(HEADERS)
    const visibleColumns = []

    headers.forEach((header) => {
      const columnName = header.dataset.columnName
      const defaultVisible = header.dataset.defaultVisible === "true"

      // Determine if column should be visible
      let shouldShow
      if (visibility && visibility.hasOwnProperty(columnName)) {
        shouldShow = visibility[columnName]
      } else {
        shouldShow = defaultVisible
      }

      if (shouldShow) {
        visibleColumns.push(columnName)
      }
    })

    // Current filters/sort live in the turbo-frame src (drawer and sort links update it,
    // window.location is not touched)
    const frame = document.getElementById(`${tableName}_content`)
    const currentUrl = new URL(frame?.src || window.location.href, window.location.href)
    const params = new URLSearchParams()

    // Add visible columns
    if (visibleColumns.length > 0) {
      params.set('visible_columns', visibleColumns.join(','))
    }

    // Add filters from current URL (Rails nested params format: filters[column][op], filters[column][value])
    currentUrl.searchParams.forEach((value, key) => {
      if (key.startsWith('filters[')) {
        params.set(key, value)
      } else if (key === 'sort_column' || key === 'sort_direction' || key === 'sort' || key === 'search' || key === 'scope') {
        params.set(key, value)
      }
    })

    const queryString = params.toString()
    exportLinks.forEach(link => {
      const baseUrl = link.href.split('?')[0]
      link.href = queryString ? `${baseUrl}?${queryString}` : baseUrl
    })
  }

  // An export link was clicked: the browser downloads the file (the response is an attachment, the
  // page stays), the button says "Exporting..." for a moment. When more rows match than the file may
  // hold (`max_export_rows`) the table says so instead; the server refuses such an export too, which
  // is all a table without a row count (countless) gets.
  export(event) {
    this.closeExportMenu()
    const max = parseInt(event.currentTarget.dataset.maxRows, 10)
    if (Number.isFinite(max) && this.totalCount !== null && this.totalCount > max) {
      event.preventDefault()
      this.showExportNote(event.currentTarget.dataset.limitMessage)
      return
    }
    this.showExportNote(null)
    if (!this.hasExportButtonTarget || !this.hasExportButtonTextTarget) return

    const button = this.exportButtonTarget
    const buttonText = this.exportButtonTextTarget
    const originalText = buttonText.textContent
    button.classList.add('opacity-75', 'cursor-wait')
    buttonText.textContent = button.dataset.exportingText || 'Exporting...'
    setTimeout(() => {
      button.classList.remove('opacity-75', 'cursor-wait')
      buttonText.textContent = originalText
    }, 500)
  }

  // message null hides the note
  showExportNote(message) {
    if (!this.hasExportNoteTarget) return

    this.exportNoteTarget.textContent = message || ""
    this.exportNoteTarget.hidden = !message
  }

  // Escape in the export menu closes it and returns to its button
  closeExportMenu(event) {
    if (!this.hasExportMenuTarget || !this.exportMenuTarget.open) return

    this.exportMenuTarget.open = false
    if (event?.type === "keydown") {
      event.preventDefault()
      this.exportMenuTarget.querySelector("summary")?.focus()
    }
  }

  closeExportMenuOutside(event) {
    if (this.hasExportMenuTarget && !this.exportMenuTarget.contains(event.target)) this.closeExportMenu()
  }

  // Row click (`row_link` and/or `row_click`). Fires a cancelable `infotable:row-click` on the row;
  // when nothing calls preventDefault() the click falls back to following the row's link.
  handleRowClick(event) {
    const row = event.currentTarget

    // Clicks on controls inside the row belong to those controls, clicks on editable cells to the editor
    if (event.target.closest("a, button, summary, details, label, input, select, textarea, td[data-editable]")) return

    const url = row.dataset.rowLink || null
    const data = { ...row.dataset }
    delete data.rowLink
    delete data.action

    const click = new CustomEvent("infotable:row-click", {
      bubbles: true,
      cancelable: true,
      detail: { id: row.id || null, url, data, originalEvent: event }
    })
    if (!row.dispatchEvent(click) || !url) return

    // Cmd on Mac, Ctrl elsewhere: new tab
    if (event.metaKey || event.ctrlKey) {
      window.open(url, "_blank")
    } else {
      window.Turbo ? window.Turbo.visit(url) : (window.location.href = url)
    }
  }

  // ---- Column widths ----------------------------------------------------------
  // Every header gets a drag handle on its right edge (pointer drag, or arrow keys while it is
  // focused). The width is written to the header and each cell of the column and remembered in
  // localStorage as { columnName: px }. Double-click on a handle goes back to the table's width.

  static MIN_COLUMN_WIDTH = 60
  static MAX_COLUMN_WIDTH = 800

  loadColumnWidths() {
    try {
      const stored = JSON.parse(localStorage.getItem(`infotable_column_widths_${this.nameValue}`) || "{}")
      return stored && typeof stored === "object" ? stored : {}
    } catch (e) {
      return {}
    }
  }

  saveColumnWidths(widths) {
    try {
      const key = `infotable_column_widths_${this.nameValue}`
      Object.keys(widths).length ? localStorage.setItem(key, JSON.stringify(widths)) : localStorage.removeItem(key)
    } catch (e) {
      // storage unavailable (private window): the width still applies until the next load
    }
  }

  columnTable() {
    return this.element.querySelector("table") || document.getElementById(`${this.nameValue}_content`)?.querySelector("table")
  }

  // Writes one column's width to its header and cells (to the cells of `onlyRows` alone when given).
  // null restores the width the table was rendered with.
  setColumnWidth(table, columnName, width, onlyRows = null) {
    const escaped = CSS.escape(columnName)
    const cells = onlyRows
      ? onlyRows.map(row => row.querySelector(`:scope > td[data-column-name="${escaped}"]`)).filter(Boolean)
      : table.querySelectorAll(`:scope > thead > tr > th[data-column-name="${escaped}"], :scope > tbody > tr > td[data-column-name="${escaped}"], :scope > tfoot > tr > td[data-column-name="${escaped}"]`)

    cells.forEach(cell => {
      // Remember how the server rendered the cell (action columns have width/min-width but no max-width)
      if (cell.dataset.defaultWidth === undefined) {
        cell.dataset.defaultWidth = cell.style.width
        cell.dataset.defaultMaxWidth = cell.style.maxWidth
        cell.dataset.defaultMinWidth = cell.style.minWidth
      }

      if (width === null) {
        cell.style.width = cell.dataset.defaultWidth
        cell.style.maxWidth = cell.dataset.defaultMaxWidth
        cell.style.minWidth = cell.dataset.defaultMinWidth
      } else {
        cell.style.width = cell.style.maxWidth = cell.style.minWidth = `${width}px`
      }
    })
    this.updateResizeValue(table.querySelector(`th[data-column-name="${escaped}"]`))
  }

  applyColumnWidths(onlyRows = null) {
    const table = this.columnTable()
    if (!table) return

    const widths = this.loadColumnWidths()
    Object.entries(widths).forEach(([name, width]) => {
      if (Number.isFinite(width)) this.setColumnWidth(table, name, width, onlyRows)
    })

    if (this.resizableValue && !onlyRows) this.addResizeHandles(table)
  }

  addResizeHandles(table) {
    table.querySelectorAll(HEADERS).forEach(header => {
      if (header.querySelector("[data-resize-handle]")) return

      const handle = document.createElement("div")
      handle.setAttribute("data-resize-handle", "")
      handle.setAttribute("role", "separator")
      handle.setAttribute("aria-orientation", "vertical")
      handle.setAttribute("aria-label", `${header.textContent.trim()}: ${this.resizeLabel()}`)
      handle.setAttribute("aria-valuemin", this.constructor.MIN_COLUMN_WIDTH)
      handle.setAttribute("aria-valuemax", this.constructor.MAX_COLUMN_WIDTH)
      handle.tabIndex = 0
      handle.className = "absolute top-0 bottom-0 right-0 w-2 cursor-col-resize touch-none select-none hover:bg-indigo-400/40 focus:bg-indigo-400/60 focus:outline-none"

      handle.addEventListener("pointerdown", event => this.startResize(event, header, handle))
      handle.addEventListener("keydown", event => this.resizeWithKeys(event, header))
      // Other columns and the window change the width too
      handle.addEventListener("focus", () => this.updateResizeValue(header))
      handle.addEventListener("dblclick", event => { event.stopPropagation(); this.resetColumnWidth(header) })
      handle.addEventListener("click", event => { event.preventDefault(); event.stopPropagation() })

      header.appendChild(handle)
      this.updateResizeValue(header)
    })
  }

  // A separator that takes focus has to tell its position: the width in px, within the limits of resizing
  updateResizeValue(header) {
    header?.querySelector("[data-resize-handle]")
      ?.setAttribute("aria-valuenow", this.clampColumnWidth(header.getBoundingClientRect().width))
  }

  resizeLabel() {
    return this.element.dataset.resizeLabel || "resize column"
  }

  startResize(event, header, handle) {
    if (event.button !== undefined && event.button !== 0) return
    event.preventDefault()
    event.stopPropagation()

    const table = header.closest("table")
    const name = header.dataset.columnName
    const startX = event.clientX
    const startWidth = header.getBoundingClientRect().width
    let width = startWidth

    handle.setPointerCapture?.(event.pointerId)

    const move = moveEvent => {
      width = this.clampColumnWidth(startWidth + (moveEvent.clientX - startX))
      this.setColumnWidth(table, name, width)
    }
    const stop = () => {
      handle.removeEventListener("pointermove", move)
      handle.removeEventListener("pointerup", stop)
      handle.removeEventListener("pointercancel", stop)
      this.commitColumnWidth(name, width)
    }

    handle.addEventListener("pointermove", move)
    handle.addEventListener("pointerup", stop)
    handle.addEventListener("pointercancel", stop)
  }

  resizeWithKeys(event, header) {
    const step = event.shiftKey ? 50 : 10
    const delta = { ArrowLeft: -step, ArrowRight: step }[event.key]
    if (delta === undefined) return

    event.preventDefault()
    event.stopPropagation()
    const width = this.clampColumnWidth(header.getBoundingClientRect().width + delta)
    this.setColumnWidth(header.closest("table"), header.dataset.columnName, width)
    this.commitColumnWidth(header.dataset.columnName, width)
  }

  resetColumnWidth(header) {
    const name = header.dataset.columnName
    this.setColumnWidth(header.closest("table"), name, null)
    const widths = this.loadColumnWidths()
    delete widths[name]
    this.saveColumnWidths(widths)
    this.applyColumnPinning()
    this.updateExportLink()
  }

  clampColumnWidth(width) {
    return Math.round(Math.min(this.constructor.MAX_COLUMN_WIDTH, Math.max(this.constructor.MIN_COLUMN_WIDTH, width)))
  }

  commitColumnWidth(name, width) {
    const widths = this.loadColumnWidths()
    widths[name] = width
    this.saveColumnWidths(widths)
    // pinned columns are positioned from the widths of the columns before them
    this.applyColumnPinning()
  }

  // Apply column pinning (sticky positioning) from localStorage
  // Small pushpin before a pinned column's label, tilted toward the side it is pinned to
  addPinIcon(header, side) {
    const tilt = side === "left" ? "-rotate-45" : "rotate-45"
    header.insertAdjacentHTML("afterbegin", `<svg data-pin-icon aria-hidden="true" class="inline-block w-3 h-3 mr-1 -mt-0.5 text-indigo-500 ${tilt}" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" viewBox="0 0 24 24"><path d="M12 17v5"/><path d="M9 10.76a2 2 0 0 1-1.11 1.79l-1.78.9A2 2 0 0 0 5 15.24V16a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1v-.76a2 2 0 0 0-1.11-1.79l-1.78-.9A2 2 0 0 1 15 10.76V7a1 1 0 0 1 1-1 2 2 0 0 0 0-4H8a2 2 0 0 0 0 4 1 1 0 0 1 1 1z"/></svg>`)
  }

  // With `onlyRows`, the header is already pinned: only those rows get the sticky cells
  applyColumnPinning(onlyRows = null) {
    const tableName = this.nameValue
    const pinnedKey = `infotable_column_pinned_${tableName}`

    try {
      // Get pinned columns from localStorage
      let pinnedData = {}
      const stored = localStorage.getItem(pinnedKey)
      if (stored) {
        pinnedData = JSON.parse(stored)
      }

      // Try to find table in the wrapper or in turbo-frame
      let table = this.element.querySelector("table")
      if (!table) {
        const turboFrame = document.getElementById(`${tableName}_content`)
        if (turboFrame) {
          table = turboFrame.querySelector("table")
        }
      }

      if (!table) return

      let headers = Array.from(table.querySelectorAll(HEADERS))
      // Pinned cells need an opaque background that follows the row (hover, stripes): the theme's pinned_cell
      const pinnedCellClasses = (table.dataset.pinnedCellClass || "").split(/\s+/).filter(Boolean)

      // Columns the user never pinned/unpinned fall back to the table's `pinned:` default
      headers.forEach(header => {
        const name = header.dataset.columnName
        if (header.dataset.defaultPinned && !Object.prototype.hasOwnProperty.call(pinnedData, name)) {
          pinnedData[name] = header.dataset.defaultPinned
        }
      })
      const rows = onlyRows || table.querySelectorAll(ROWS)

      // Pinned columns jump to their edge, keeping their relative order, so they sit side by side
      // with no gap; unpinning restores the base order (stored order, else the server's)
      const names = headers.map(h => h.dataset.columnName)
      headers.forEach((h, i) => { if (h.dataset.pinBase === undefined) h.dataset.pinBase = String(i) })
      const storedOrder = this.loadColumnOrder(tableName)
      const base = storedOrder && this.isSchemaValid(storedOrder, names)
        ? storedOrder
        : [...headers].sort((a, b) => a.dataset.pinBase - b.dataset.pinBase).map(h => h.dataset.columnName)
      const leftNames = base.filter(n => pinnedData[n] === 'left')
      const rightNames = base.filter(n => pinnedData[n] === 'right')
      const pinOrder = [...leftNames, ...base.filter(n => !leftNames.includes(n) && !rightNames.includes(n)), ...rightNames]
      // Re-appending a node drops its focus, so only touch rows that are out of order
      const inOrder = els => els.every((el, i) => el.dataset.columnName === pinOrder[i])
      const headerRow = headers[0]?.parentElement
      if (headerRow && !inOrder(headers)) {
        const byName = new Map(headers.map(h => [h.dataset.columnName, h]))
        pinOrder.forEach(n => byName.has(n) && headerRow.appendChild(byName.get(n)))
        headers = Array.from(table.querySelectorAll(HEADERS))
      }
      rows.forEach(row => {
        const cells = Array.from(row.querySelectorAll(CELLS))
        if (inOrder(cells)) return
        const cellByName = new Map(cells.map(c => [c.dataset.columnName, c]))
        pinOrder.forEach(n => cellByName.has(n) && row.appendChild(cellByName.get(n)))
      })


      // Calculate positions for pinned columns
      let leftOffset = 0
      let rightOffset = 0

      // First pass: reset all columns
      if (!onlyRows) headers.forEach(header => {
        header.style.position = ''
        header.style.top = ''
        header.style.left = ''
        header.style.right = ''
        header.style.zIndex = ''
        header.style.removeProperty('background')
        header.style.removeProperty('background-color')
        header.style.removeProperty('background-image')
        header.style.removeProperty('background-position')
        header.style.removeProperty('background-size')
        header.style.removeProperty('background-repeat')
        header.style.removeProperty('background-attachment')
        header.style.removeProperty('opacity')
        header.style.backgroundClip = ''
        header.style.boxShadow = ''
        header.querySelectorAll('[data-pin-icon]').forEach(icon => icon.remove())
        header.classList.remove('infotable-pinned-left', 'infotable-pinned-right')
      })

      rows.forEach(row => {
        const cells = row.querySelectorAll(CELLS)
        cells.forEach(cell => {
          // Only pinned cells carry these styles, and one that stays pinned to its side is updated
          // in place below: restyling cells that do not change makes the browser restyle the table
          const side = cell.classList.contains('infotable-pinned-left') ? 'left' : cell.classList.contains('infotable-pinned-right') ? 'right' : null
          if (!side || pinnedData[cell.dataset.columnName] === side) return
          cell.style.position = ''
          cell.style.left = ''
          cell.style.right = ''
          cell.style.zIndex = ''
          cell.style.removeProperty('background')
          cell.style.removeProperty('background-color')
          cell.style.removeProperty('background-image')
          cell.style.removeProperty('background-position')
          cell.style.removeProperty('background-size')
          cell.style.removeProperty('background-repeat')
          cell.style.removeProperty('background-attachment')
          cell.style.removeProperty('opacity')
          cell.style.backgroundClip = ''
          cell.style.boxShadow = ''
          cell.classList.remove('infotable-pinned-left', 'infotable-pinned-right', ...pinnedCellClasses)
        })
      })

      // Find last left-pinned and first right-pinned columns
      let lastLeftPinned = null
      let firstRightPinned = null

      headers.forEach(header => {
        const columnName = header.dataset.columnName
        const pinned = pinnedData[columnName]
        if (pinned === 'left') {
          lastLeftPinned = columnName
        }
        if (pinned === 'right' && !firstRightPinned) {
          firstRightPinned = columnName
        }
      })

      // Apply sticky positioning for pinned columns (right ones from the outer edge inwards)
      const rightPinnedHeaders = headers.filter(h => pinnedData[h.dataset.columnName] === 'right')
      const applyOrder = [...headers.filter(h => pinnedData[h.dataset.columnName] === 'left'), ...rightPinnedHeaders.reverse()]
      applyOrder.forEach(header => {
        const columnName = header.dataset.columnName
        const pinned = pinnedData[columnName]

        // Rows added later go where their header already sits: measuring widths would make the
        // browser lay out the whole (possibly very long) table
        if (onlyRows) {
          leftOffset = parseFloat(header.style.left) || 0
          rightOffset = parseFloat(header.style.right) || 0
        }

        if (pinned === 'left') {
          // Get existing inline styles
          const existingStyles = header.getAttribute('style') || ''

          // Build comprehensive style string with all !important flags
          const newStyles = `
            position: sticky !important;
            top: 0px !important;
            left: ${leftOffset}px !important;
            z-index: 30 !important;
            opacity: 1 !important;
            background-clip: padding-box !important;
            box-shadow: ${columnName === lastLeftPinned ? LEFT_EDGE : 'none'} !important;
            ${existingStyles}
          `.replace(/\s+/g, ' ').trim()

          // Set all styles at once via setAttribute (most aggressive method)
          if (!onlyRows) {
            header.setAttribute('style', newStyles)
            header.classList.add('infotable-pinned-left')
            this.addPinIcon(header, 'left')
          }


          // Apply to cells in all rows
          rows.forEach(row => {
            const cell = row.querySelector(`:scope > td[data-column-name="${columnName}"]`)
            if (cell?.classList.contains('infotable-pinned-left')) {
              cell.style.setProperty('left', `${leftOffset}px`, 'important')
              cell.style.setProperty('box-shadow', columnName === lastLeftPinned ? LEFT_EDGE : 'none', 'important')
            } else if (cell) {
              // Get existing inline styles
              const existingStyles = cell.getAttribute('style') || ''

              // Build comprehensive style string
              const newStyles = `
                position: sticky !important;
                left: ${leftOffset}px !important;
                z-index: 15 !important;
                opacity: 1 !important;
                background-clip: padding-box !important;
                box-shadow: ${columnName === lastLeftPinned ? LEFT_EDGE : 'none'} !important;
                ${existingStyles}
              `.replace(/\s+/g, ' ').trim()

              cell.setAttribute('style', newStyles)
              cell.classList.add('infotable-pinned-left', ...pinnedCellClasses)

            }
          })

          if (!onlyRows) leftOffset += header.offsetWidth
        } else if (pinned === 'right') {
          // Get existing inline styles
          const existingStyles = header.getAttribute('style') || ''

          // Build comprehensive style string
          const newStyles = `
            position: sticky !important;
            top: 0px !important;
            right: ${rightOffset}px !important;
            z-index: 30 !important;
            opacity: 1 !important;
            background-clip: padding-box !important;
            box-shadow: ${columnName === firstRightPinned ? RIGHT_EDGE : 'none'} !important;
            ${existingStyles}
          `.replace(/\s+/g, ' ').trim()

          if (!onlyRows) {
            header.setAttribute('style', newStyles)
            header.classList.add('infotable-pinned-right')
            this.addPinIcon(header, 'right')
          }


          // Apply to cells in all rows
          rows.forEach(row => {
            const cell = row.querySelector(`:scope > td[data-column-name="${columnName}"]`)
            if (cell?.classList.contains('infotable-pinned-right')) {
              cell.style.setProperty('right', `${rightOffset}px`, 'important')
              cell.style.setProperty('box-shadow', columnName === firstRightPinned ? RIGHT_EDGE : 'none', 'important')
            } else if (cell) {
              // Get existing inline styles
              const existingStyles = cell.getAttribute('style') || ''

              // Build comprehensive style string
              const newStyles = `
                position: sticky !important;
                right: ${rightOffset}px !important;
                z-index: 15 !important;
                opacity: 1 !important;
                background-clip: padding-box !important;
                box-shadow: ${columnName === firstRightPinned ? RIGHT_EDGE : 'none'} !important;
                ${existingStyles}
              `.replace(/\s+/g, ' ').trim()

              cell.setAttribute('style', newStyles)
              cell.classList.add('infotable-pinned-right', ...pinnedCellClasses)

            }
          })

          if (!onlyRows) rightOffset += header.offsetWidth
        }
      })
    } catch (e) {
      console.warn("Failed to apply column pinning", e)
    }
  }
}
