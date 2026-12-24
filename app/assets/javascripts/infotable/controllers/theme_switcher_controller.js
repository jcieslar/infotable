import { Controller } from "@hotwired/stimulus"

// The theme switcher (`theme_switcher`), on the table's wrapper. The user's choice is kept in
// localStorage per table and travels as ?theme= on the content frame's URL, so every page, sort,
// infinite-scroll page, edit and footer refresh renders with it. The page around the frame
// (header bar, toolbar, drawer search, dialog) is rendered once, so its slot classes are swapped here.
// The frame starts lazy: a stored choice is applied before it loads, so the table renders once.
export default class extends Controller {
  static targets = ["choice"]
  static values = { name: String, current: String, slots: Object }

  connect() {
    const stored = this.read()
    if (stored && stored !== this.currentValue && this.slotsValue[stored] && this.offered(stored)) {
      this.apply(stored)
    }
    this.syncChoices()
    const frame = this.frame()
    if (frame) frame.loading = "eager"
  }

  choose(event) {
    const name = event.target.value
    if (!this.slotsValue[name] || name === this.currentValue) return

    this.write(name)
    this.apply(name)
  }

  apply(name) {
    const from = this.slotsValue[this.currentValue] || {}
    const to = this.slotsValue[name]
    this.element.querySelectorAll("[data-infotable-slot]").forEach(element => {
      if (element.closest("turbo-frame[id$='_content']")) return

      const slot = element.dataset.infotableSlot
      const next = (to[slot] || "").split(/\s+/).filter(Boolean)
      const previous = (from[slot] || "").split(/\s+/).filter(token => token && !next.includes(token))
      element.classList.remove(...previous)
      element.classList.add(...next)
    })

    const frame = this.frame()
    if (frame?.getAttribute("src")) {
      const url = new URL(frame.getAttribute("src"), window.location.href)
      url.searchParams.set("theme", name)
      frame.src = url.pathname + url.search
    }
    this.currentValue = name
    this.syncChoices()
  }

  syncChoices() {
    this.choiceTargets.forEach(choice => { choice.checked = choice.value === this.currentValue })
  }

  offered(name) {
    return this.choiceTargets.some(choice => choice.value === name)
  }

  frame() {
    return document.getElementById(`${this.nameValue}_content`)
  }

  get storageKey() {
    return `infotable_theme_${this.nameValue}`
  }

  read() {
    try { return localStorage.getItem(this.storageKey) } catch { return null }
  }

  write(name) {
    try { localStorage.setItem(this.storageKey, name) } catch { /* storage full or blocked: the choice lasts until reload */ }
  }
}
