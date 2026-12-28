/**
 * The pictures of a PDF's design (cover photo, background photo, profile
 * pictures), prepared as components/tools/ChatPdfTool.vue prepares them. The
 * app hands them over as data URLs; a pattern background needs none.
 */
import type { ChatViewOptions } from "~/utils/pdf/chatStyles";
import { avatarPhoto, coverPhoto, patternWallpaper, photoWallpaper, resolveStyle } from "~/utils/pdf/chatDesign";
import { chatGeometry } from "~/utils/pdf/chatPdf";

export interface PdfImages {
  background?: string;
  cover?: string;
  avatars?: Record<string, string>;
}

const blob = async (dataUrl: string) => (await fetch(dataUrl)).blob();

export async function designAssets(options: ChatViewOptions, images: PdfImages = {}) {
  const { wallpaper, cover } = options;
  const geometry = chatGeometry(options.paper);
  const style = resolveStyle(options);
  return {
    wallpaper:
      wallpaper.kind === "pattern"
        ? patternWallpaper(wallpaper.pattern, style, geometry)
        : wallpaper.kind === "photo" && images.background
          ? await photoWallpaper(await blob(images.background), style.page, wallpaper.dim, geometry)
          : null,
    coverPhoto: cover.photo && images.cover ? await coverPhoto(await blob(images.cover)) : null,
    avatars: Object.fromEntries(
      await Promise.all(
        options.avatars
          .filter((name) => images.avatars?.[name])
          .map(async (name) => [name, await avatarPhoto(await blob(images.avatars![name]))]),
      ),
    ) as Record<string, string>,
  };
}
