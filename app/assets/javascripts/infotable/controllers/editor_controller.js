import { Controller } from "@hotwired/stimulus"

// Editing of `editable:` columns, on the table's wrapper next to infotable--table.
//
// Inline: double-click, Enter or F2 on an editable cell loads that cell's editor into a turbo-frame
// inside it. Enter, leaving the field, or picking a select option / ticking a checkbox saves;
// Escape (and leaving an unchanged field) puts the cell back. Ctrl/Cmd+Enter saves a textarea.
// Modal: a row's edit button loads a form with every editable column into the table's <dialog>.
//
// A save answers with a Turbo Stream that replaces the row. The new row is an `updatedRow` target:
// it gets the user's column order, visibility, widths and pins, and fires `infotable:row-updated`.
// With `aggregate:` columns the footer totals are reloaded too (the table lays the new footer out).
export default class extends Controller {
  static values = { editUrl: String, inlineFrame: String, forbiddenText: String, errorText: String, errorClass: String, footerUrl: String }
  static targets = ["dialog", "modalFrame", "updatedRow"]

  // The cell being edited: { cell, row, column, html, frame, initial, saving }
  editing = null
  // The row a save is waiting for: { row, column } (column null for the modal form)
  pending = null

  disconnect() {
    this.cancel()
  }

  dblclick(event) {
    const cell = event.target.closest("td[data-editable]")
    if (!cell || !this.owns(cell) || this.editing?.cell === cell || event.target.closest("a, button, input, select, textarea")) return

    window.getSelection()?.removeAllRanges()
    this.open(cell)
  }

  keydown(event) {
    const editing = this.editing
    if (editing && editing.cell.contains(event.target)) {
      if (event.key === "Escape") {
        event.preventDefault()
        event.stopPropagation()
        this.cancel(true)
      } else if (event.key === "Enter" && this.isField(event.target) && (event.target.tagName !== "TEXTAREA" || event.metaKey || event.ctrlKey)) {
        event.preventDefault()
        this.commit(editing)
      }
      return
    }

    const cell = event.target.closest?.("td[data-editable]")
    if (cell === event.target && this.owns(cell) && (event.key === "Enter" || event.key === "F2")) {
      event.preventDefault()
      this.open(cell)
    }
  }

  click(event) {
    const button = event.target.closest("[data-infotable-edit-row]")
    if (button && this.owns(button)) this.openModal(button.closest("tr"))
  }

  // Leaving the cell saves a changed value and puts an unchanged one back. Checked on the next
  // tick: focus moving inside the cell, or the window losing focus, keeps the editor open.
  focusout(event) {
    const editing = this.editing
    if (!editing || !editing.cell.contains(event.target)) return

    setTimeout(() => {
      if (this.editing !== editing || editing.saving || editing.cell.contains(document.activeElement)) return
      this.commit(editing)
    }, 0)
  }

  change(event) {
    const editing = this.editing
    if (!editing || !editing.cell.contains(event.target)) return
    if (event.target.tagName === "SELECT" || event.target.type === "checkbox") this.commit(editing)
  }

  submitStart(event) {
    const form = event.target
    if (this.editing?.frame.contains(form)) {
      this.editing.saving = true
      this.pending = { row: this.editing.row, column: this.editing.column }
    } else if (this.hasDialogTarget && this.dialogTarget.contains(form)) {
      this.pending = { row: this.modalRow, column: null }
    }
  }

  submitEnd(event) {
    const form = event.target
    const inline = this.editing?.frame.contains(form)
    const modal = this.hasDialogTarget && this.dialogTarget.contains(form)
    if (!inline && !modal) return

    if (!event.detail.success) {
      this.pending = null
      if (inline) this.editing.saving = false
    } else if (inline) {
      this.editing = null // the stream replaces (or removes) the row, editor included
    } else {
      this.dialogTarget.close()
    }
  }

  updatedRowTargetConnected(row) {
    row.removeAttribute("data-infotable--editor-target")
    const table = this.application.getControllerForElementAndIdentifier(this.element, "infotable--table")
    table?.layOutAddedRows() // the table lays out inserted rows; done now, before the focus and the event

    const pending = this.pending
    if (pending?.row === row.id) {
      this.pending = null
      if (this.editing?.row === row.id) this.editing = null
      if (!document.activeElement || document.activeElement === document.body) {
        const selector = pending.column ? `td[data-column-name="${CSS.escape(pending.column)}"]` : "[data-infotable-edit-row]"
        row.querySelector(selector)?.focus()
      }
    }

    row.dispatchEvent(new CustomEvent("infotable:row-updated", {
      bubbles: true,
      detail: { id: row.id, recordId: row.dataset.recordId, table: table?.nameValue }
    }))
    this.refreshFooter(table?.nameValue)
  }

  // The totals of the table's current filters, search and scope (the content frame's params)
  async refreshFooter(tableName) {
    const frame = tableName && document.getElementById(`${tableName}_content`)
    if (!this.footerUrlValue || !frame?.src) return

    const url = new URL(this.footerUrlValue, window.location.href)
    for (const [key, value] of new URL(frame.src, window.location.href).searchParams) {
      if (!["page", "per_page", "sort", "sort_column", "sort_direction", "format"].includes(key)) url.searchParams.append(key, value)
    }

    this.footerRequest?.abort() // a later save wins
    const request = this.footerRequest = new AbortController()
    try {
      const response = await fetch(url, { headers: { Accept: "text/vnd.turbo-stream.html" }, credentials: "same-origin", signal: request.signal })
      if (response.ok) window.Turbo?.renderStreamMessage(await response.text())
    } catch (error) {
      if (error.name !== "AbortError") console.warn("Could not reload the table footer", error)
    }
  }

  open(cell) {
    const row = cell.closest("tr")
    if (!row?.dataset.recordId) return
    this.cancel()

    const frame = document.createElement("turbo-frame")
    frame.id = this.inlineFrameValue
    frame.className = "block"
    frame.innerHTML = cell.innerHTML // the value stays on screen while the editor loads
    // The frame sits inside the table's own frame: its load is not a table load
    frame.addEventListener("turbo:frame-load", event => { event.stopPropagation(); this.inlineLoaded(frame) })
    frame.addEventListener("turbo:frame-missing", event => this.frameMissing(event))

    this.editing = { cell, row: row.id, column: cell.dataset.columnName, html: cell.innerHTML, frame }
    cell.dataset.editing = "" // styles the cell while its editor is open
    cell.replaceChildren(frame)
    frame.src = this.editUrl(row.dataset.recordId, cell.dataset.columnName)
  }

  // Loaded, or re-rendered with errors after a failed save
  inlineLoaded(frame) {
    const editing = this.editing
    if (editing?.frame !== frame) return

    editing.saving = false
    const form = frame.querySelector("form")
    if (form && editing.initial === undefined) editing.initial = this.serialize(form)

    const field = frame.querySelector("input:not([type=hidden]), select, textarea")
    field?.focus()
    if (field?.select && field.tagName !== "SELECT" && field.type !== "checkbox") field.select()
  }

  // Saves when the value changed, puts the cell back otherwise
  commit(editing) {
    const form = editing.frame.querySelector("form")
    if (form && this.serialize(form) !== editing.initial) {
      form.requestSubmit()
    } else {
      this.cancel(editing.cell.contains(document.activeElement))
    }
  }

  cancel(focus = false) {
    const editing = this.editing
    if (!editing) return

    this.editing = null
    editing.cell.innerHTML = editing.html
    delete editing.cell.dataset.editing
    if (focus) editing.cell.focus()
  }

  openModal(row) {
    if (!this.hasDialogTarget || !row?.dataset.recordId) return
    this.cancel()

    this.modalRow = row.id
    this.modalFrameTarget.src = this.editUrl(row.dataset.recordId)
    this.dialogTarget.showModal()
  }

  modalLoaded() {
    this.modalFrameTarget.querySelector("input:not([type=hidden]), select, textarea")?.focus()
  }

  closeModal() {
    this.dialogTarget.close()
  }

  // Closed by Save, Cancel or Escape: empty it, so the next row does not show this one's form
  modalClosed() {
    this.modalFrameTarget.removeAttribute("src")
    this.modalFrameTarget.replaceChildren()
    this.modalRow = null
  }

  // A 403/404 (row refused, gone, or no longer in the table) has no editor frame to show
  frameMissing(event) {
    event.preventDefault()
    const message = document.createElement("p")
    message.setAttribute("role", "alert")
    message.tabIndex = -1
    message.className = `whitespace-normal ${this.errorClassValue}`
    message.textContent = event.detail.response?.status === 403 ? this.forbiddenTextValue : this.errorTextValue
    event.target.replaceChildren(message)
    message.focus()
  }

  // The form renders in the table's current theme (the theme switcher keeps it on the frame's URL)
  editUrl(id, column = null) {
    const url = new URL(this.editUrlValue.replace("__ID__", encodeURIComponent(id)), window.location.href)
    if (column) url.searchParams.set("column", column)
    const frame = this.element.querySelector("turbo-frame[id$='_content'][src]")
    const theme = frame && new URL(frame.getAttribute("src"), window.location.href).searchParams.get("theme")
    if (theme) url.searchParams.set("theme", theme)
    return url.toString()
  }

  isField(element) {
    return ["INPUT", "SELECT", "TEXTAREA"].includes(element.tagName)
  }

  // A cell of this table, not of a table inside one of its row_detail rows
  owns(element) {
    return element.closest('[data-controller~="infotable--table"]') === this.element
  }

  serialize(form) {
    return new URLSearchParams(new FormData(form)).toString()
  }
}
