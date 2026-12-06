import { getDeviceLanguageTag } from './lib/i18n'
import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import './index.css'
import App from './App'
import ErrorBoundary from './components/ErrorBoundary'
import { telemetry } from './lib/telemetry'
import { isReloadNavigation } from './lib/pageSession'
import { APP_DISPLAY_NAME } from './lib/appName'

// The page title is the one place index.html would name the app; it comes
// from the single source instead (roadmap P1-07).
document.title = APP_DISPLAY_NAME
document.documentElement.lang = getDeviceLanguageTag()

// A page loaded by a web view reload is not a new session: its launch and
// open are tagged as a reload, so they can be left out (P1-13).
telemetry.init({ isReload: isReloadNavigation })

// Errors that never reach the React error boundary (async code, event
// handlers) — counted by name only, so field crashes are at least visible.
window.addEventListener('unhandledrejection', e => telemetry.trackError('unhandled_rejection', e.reason))
window.addEventListener('error', e => {
  // Resource load failures (img/script) also dispatch 'error' but carry no Error.
  if (e.error) telemetry.trackError('window_error', e.error)
})

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <ErrorBoundary>
      <App />
    </ErrorBoundary>
  </StrictMode>,
)
