/**
 * The site's own ~/composables/useAnalytics, with its events sent to the app
 * (Telemetry.swift → Firebase → the same GA4 property) instead of gtag.js.
 * `window.gtag` is set before the site's code ever calls it, so its
 * ensureGtag keeps this one; `config` calls (content groups) are dropped.
 */
declare global {
  interface Window {
    webkit?: { messageHandlers?: Record<string, { postMessage(body: unknown): void }> };
  }
}

window.gtag = (command: unknown, name: unknown, params?: Record<string, unknown>) => {
  if (command !== "event" || typeof name !== "string") return;
  // Firebase takes strings and numbers only; GA4 shows web booleans as text.
  const clean = Object.fromEntries(
    Object.entries(params ?? {}).map(([key, value]) => [key, typeof value === "boolean" ? String(value) : value]),
  );
  window.webkit?.messageHandlers?.analytics?.postMessage({ name, params: clean });
};

export * from "../../web/composables/useAnalytics";
