// A background job, such as Auto Reconcile, broadcasts its report as a flash and then a page refresh. The refreshed
// page comes from the server with an empty flash, which would wipe the report as soon as it appeared, so a refresh
// that arrives by stream keeps the flash on screen. Turbo may skip a refresh, so the mark expires.
const REFRESH_WINDOW_MS = 5000
let refreshRequestedAt = null

document.addEventListener("turbo:before-stream-render", (event) => {
  if (event.target.getAttribute("action") === "refresh") refreshRequestedAt = Date.now()
})

document.addEventListener("turbo:before-render", (event) => {
  const byStream = refreshRequestedAt !== null && Date.now() - refreshRequestedAt < REFRESH_WINDOW_MS
  refreshRequestedAt = null
  if (!byStream) return

  const current = document.getElementById("flash")
  const incoming = event.detail.newBody.querySelector("#flash")
  if (current && incoming && current.textContent.trim() !== "" && incoming.textContent.trim() === "") {
    incoming.replaceWith(current.cloneNode(true))
  }
})
