import { Controller } from "@hotwired/stimulus"

// Keyboard navigation over the rows, on the table's wrapper. One row is in the tab order at a time
// (roving tabindex). On a row: Up/Down/Home/End/PageUp/PageDown move (past open detail rows), Enter
// follows the row's link or fires its row-click (Ctrl/Cmd+Enter: new tab), Space ticks its checkbox,
// Right opens its row_detail (once open: enters its first editable cell), Left closes it, Escape
// leaves the table. On an editable cell (Enter/F2 belong to the editor):
// Up/Down go to the same column in the next row, Left/Right to the neighbouring editable cell,
// Escape back to the row. Anywhere in the table but a field, "/" focuses the search box.
export default class extends Controller {
  connect() {
    this.reset()
  }

  // After the rows (re)load or a save replaces one: keep the current row, else the first is the way in
  reset() {
    const row = this.current?.isConnected ? this.current : this.rowById(this.currentId) || this.element.querySelector("tr.infotable-row")
    if (!row) return

    this.makeCurrent(row)
    const area = row.closest("table")?.parentElement
    if (area) {
      // keep a focused row clear of the sticky header and footer when it scrolls into view
      area.style.scrollPaddingTop = `${area.querySelector("thead")?.offsetHeight || 0}px`
      area.style.scrollPaddingBottom = `${area.querySelector("tfoot")?.offsetHeight || 0}px`
    }
  }

  focusin(event) {
    const row = event.target.closest?.("tr.infotable-row")
    if (row && this.owns(row)) this.makeCurrent(row)
  }

  keydown(event) {
    if (event.defaultPrevented || event.altKey) return
    const target = event.target

    if (event.key === "/" && !this.isField(target) && !event.ctrlKey && !event.metaKey) {
      this.focusSearch(event)
      return
    }

    if (event.key === "Escape" && target === this.searchBox() && this.current?.isConnected) {
      event.preventDefault()
      this.focus(this.current)
      return
    }

    const row = target.closest?.("tr.infotable-row")
    if (!row || !this.owns(row)) return

    if (target === row) {
      this.rowKey(event, row)
    } else if (target.matches("td[data-editable]")) {
      this.cellKey(event, row, target)
    }
  }

  rowKey(event, row) {
    if (event.key === "Enter") {
      if (!row.dataset.rowLink && !row.dataset.action?.includes("handleRowClick")) return
      event.preventDefault()
      row.dispatchEvent(new MouseEvent("click", { bubbles: true, cancelable: true, ctrlKey: event.ctrlKey, metaKey: event.metaKey, shiftKey: event.shiftKey }))
      return
    }
    if (event.ctrlKey || event.metaKey) return

    const toggle = row.querySelector(":scope > td > button[data-detail-url]")
    const expanded = toggle?.getAttribute("aria-expanded") === "true"
    let next
    switch (event.key) {
      case "ArrowDown": next = this.siblingRow(row, true); break
      case "ArrowUp": next = this.siblingRow(row, false); break
      case "Home": next = this.rows(row)[0]; break
      case "End": next = this.rows(row).at(-1); break
      case "PageDown": next = this.step(row, this.pageSize(row)); break
      case "PageUp": next = this.step(row, -this.pageSize(row)); break
      case "ArrowRight":
        if (toggle && !expanded) {
          event.preventDefault()
          toggle.click()
          return
        }
        next = this.editableCells(row)[0]
        break
      case "ArrowLeft":
        if (!expanded) return
        event.preventDefault()
        toggle.click()
        return
      case " ": {
        const checkbox = row.querySelector('input[type="checkbox"][data-infotable--table-target="rowCheckbox"]')
        if (!checkbox) return
        event.preventDefault()
        checkbox.click()
        return
      }
      case "Escape":
        event.preventDefault()
        row.blur()
        return
      default: return
    }

    event.preventDefault()
    if (next) this.focus(next)
  }

  cellKey(event, row, cell) {
    if (event.ctrlKey || event.metaKey || event.shiftKey) return

    let next
    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      const other = this.siblingRow(row, event.key === "ArrowDown")
      if (!other) return
      next = other.querySelector(`td[data-editable][data-column-name="${CSS.escape(cell.dataset.columnName)}"]`) || other
    } else if (event.key === "ArrowLeft" || event.key === "ArrowRight") {
      const cells = this.editableCells(row)
      const index = cells.indexOf(cell) + (event.key === "ArrowRight" ? 1 : -1)
      next = index < 0 ? row : cells[index]
    } else if (event.key === "Escape") {
      next = row
    }
    if (!next) return

    event.preventDefault()
    this.focus(next)
  }

  makeCurrent(row) {
    if (this.current && this.current !== row && this.current.isConnected) this.current.tabIndex = -1
    if (row.tabIndex !== 0) row.tabIndex = 0
    // the theme's focus ring (row_focus slot), added once a row can take focus
    const focusClasses = (row.closest("table")?.dataset.rowFocusClass || "").split(/\s+/).filter(Boolean)
    if (focusClasses.length) row.classList.add(...focusClasses)
    this.current = row
    this.currentId = row.id
  }

  focus(element) {
    const row = element.closest("tr.infotable-row")
    if (row) this.makeCurrent(row)
    element.focus({ preventScroll: true })
    element.scrollIntoView({ block: "nearest", inline: "nearest" })
  }

  step(row, offset) {
    const rows = this.rows(row)
    return rows[Math.min(rows.length - 1, Math.max(0, rows.indexOf(row) + offset))]
  }

  // The table's rows, without the detail rows between them
  rows(row) {
    return Array.from(row.parentElement.children).filter(other => other.classList.contains("infotable-row"))
  }

  siblingRow(row, forward) {
    let next = forward ? row.nextElementSibling : row.previousElementSibling
    while (next && !next.classList.contains("infotable-row")) next = forward ? next.nextElementSibling : next.previousElementSibling
    return next
  }

  // A row of this table, not of a table inside one of its detail rows
  owns(row) {
    return row.closest('[data-controller~="infotable--table"]') === this.element
  }

  // Rows that fit in the scrolling area, less one so a page keeps one row of context
  pageSize(row) {
    const area = row.closest("table")?.parentElement
    const visible = area ? area.clientHeight - (parseFloat(area.style.scrollPaddingTop) || 0) - (parseFloat(area.style.scrollPaddingBottom) || 0) : 0
    return Math.max(1, Math.floor(visible / Math.max(row.offsetHeight, 1)) - 1)
  }

  editableCells(row) {
    return Array.from(row.querySelectorAll("td[data-editable]")).filter(cell => cell.style.display !== "none")
  }

  rowById(id) {
    return id ? this.element.querySelector(`tr.infotable-row[id="${CSS.escape(id)}"]`) : null
  }

  // With `toolbar :rail` the search box sits in the drawer: open it first (it focuses its first control)
  focusSearch(event) {
    const search = this.element.querySelector('input[name="search"]')
    if (!search) return

    event.preventDefault()
    const select = () => { search.focus(); search.select() }
    if (search.closest("[inert]")) {
      this.application.getControllerForElementAndIdentifier(this.element, "infotable--drawer")?.open()
      setTimeout(select)
    } else {
      select()
    }
  }

  searchBox() {
    return Array.from(this.element.querySelectorAll('input[name="search"]')).find(input => !input.closest("[inert]")) || null
  }

  isField(element) {
    return element.isContentEditable || ["INPUT", "SELECT", "TEXTAREA"].includes(element.tagName)
  }
}
