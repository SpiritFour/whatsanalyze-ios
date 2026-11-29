/**
 * Replaces ~/utils/wrapped/sharing/firestore: share links store an encrypted
 * story in Firestore on the website. The app works offline and shares cards
 * instead, so preparing a link fails and the Finale says so.
 */
type ShareableKey = unknown;
export type ShareInfo = { uuid: string; encryptedKey: ShareableKey };
export type PreparedShare = { info: ShareInfo; encryptedData: string };

const offline = () => new Error("Share links are not available in the app");

export async function prepareResult(_data: string): Promise<PreparedShare> {
  throw offline();
}
export async function uploadPrepared(_prepared: PreparedShare): Promise<void> {
  throw offline();
}
export async function storeResult(_data: string): Promise<ShareInfo> {
  throw offline();
}
export class SharedStoryMissingError extends Error {}
export async function retrieveResult(..._args: unknown[]): Promise<never> {
  throw offline();
}
