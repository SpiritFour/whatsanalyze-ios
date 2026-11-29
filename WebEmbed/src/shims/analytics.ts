/**
 * The app sends no analytics ("Data Not Collected"). Replaces
 * ~/composables/useAnalytics for the web code: every tracker is a no-op.
 */
const silent: any = new Proxy({}, { get: () => () => {} });

export const analyticsWrapped = silent;
export const analyticsTools = silent;
export const analyticsChat = silent;
export const analyticsEcommerce = silent;
export const analyticsLibrary = silent;
export const analyticsSite = silent;
export const trackEvent = () => {};
export const setContentGroup = () => {};
export const getAnalyticsIds = () => ({});
export const useAnalytics = () => silent;
export const ITEM_FULL_PDF = {};
export const ITEM_PRO_SUBSCRIPTION = {};
