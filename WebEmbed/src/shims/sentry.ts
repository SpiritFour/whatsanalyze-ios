/** The app reports nothing ("Data Not Collected"): Sentry calls do nothing. */
export const captureMessage = () => {};
export const captureException = () => {};
export const addBreadcrumb = () => {};
export const setTag = () => {};
export const setContext = () => {};
export const withScope = (run: (scope: unknown) => void) => run({ setTag() {}, setExtra() {}, setContext() {} });
