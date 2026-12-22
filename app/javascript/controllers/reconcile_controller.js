import { Controller } from "@hotwired/stimulus"
import { FetchRequest } from "@rails/request.js"

// Hides an effort's row the moment one of its buttons is pressed, so the next one can be pressed at once. The
// server's turbo stream then removes the row, or shows it again with the error.
export default class extends Controller {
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
