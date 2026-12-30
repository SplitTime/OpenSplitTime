import { Controller } from "@hotwired/stimulus"
import { FetchRequest } from "@rails/request.js"

const REFRESH_WINDOW_MS = 5000

// Hides an effort's row the moment one of its buttons is pressed, so the next one can be pressed at once. The
// server's turbo stream then removes the row, or shows it again with the error.
//
// Auto Reconcile broadcasts its report as a flash and then a page refresh. The refreshed page comes from the server
// with an empty flash, which would wipe the report as soon as it appeared, so a refresh that arrives by stream keeps
// the flash on screen. Turbo may skip a refresh, so the mark expires.
export default class extends Controller {
  connect() {
    this.refreshRequestedAt = null
    this.markRefresh = this.markRefresh.bind(this)
    this.keepFlash = this.keepFlash.bind(this)
    document.addEventListener("turbo:before-stream-render", this.markRefresh)
    document.addEventListener("turbo:before-render", this.keepFlash)
  }

  disconnect() {
    document.removeEventListener("turbo:before-stream-render", this.markRefresh)
    document.removeEventListener("turbo:before-render", this.keepFlash)
  }

  markRefresh(event) {
    if (event.target.getAttribute("action") === "refresh") this.refreshRequestedAt = Date.now()
  }

  keepFlash(event) {
    const byStream = this.refreshRequestedAt !== null && Date.now() - this.refreshRequestedAt < REFRESH_WINDOW_MS
    this.refreshRequestedAt = null
    if (!byStream) return

    const current = document.getElementById("flash")
    const incoming = event.detail.newBody.querySelector("#flash")
    if (current && incoming && current.textContent.trim() !== "" && incoming.textContent.trim() === "") {
      incoming.replaceWith(current.cloneNode(true))
    }
  }

  async submit(event) {
    event.preventDefault()
    const form = event.target
    const row = form.closest("[data-reconcile-row]")
    if (row) row.hidden = true

    try {
      const request = new FetchRequest(form.method, form.action, {
        body: new FormData(form),
        responseKind: "turbo-stream",
      })
      const response = await request.perform()
      if (!response.ok && !response.unprocessableEntity) this.restore(row)
    } catch {
      this.restore(row)
    }
  }

  restore(row) {
    if (!row) return

    row.hidden = false
    const error = row.querySelector("[data-reconcile-error]")
    if (error) error.hidden = false
  }
}
