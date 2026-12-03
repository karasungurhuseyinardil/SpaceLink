import { ApiError, createApiClient, unwrap, type Schemas } from "@spacelink/api-client";

const baseUrl = ((import.meta.env.VITE_API_BASE_URL as string | undefined) ?? "http://localhost:5090").replace(/\/api\/v1\/?$/, "");

/** The site uses only public, anonymous endpoints. */
export const api = createApiClient({ baseUrl });

export type Platform = "windows" | "android";
export type Release = Schemas["Public.ReleaseDto"];
export type SiteConfig = Schemas["Public.SiteConfigDto"];
export type ContactRequest = Schemas["Public.ContactRequest"];

let siteConfig: Promise<SiteConfig> | null = null;

/** One request per page view, shared by the announcement bar and the download section; a failure can be retried. */
export function fetchSiteConfig(retry = false): Promise<SiteConfig> {
  if (!siteConfig || retry) {
    siteConfig = unwrap(api.GET("/api/v1/public/site-config"));
    siteConfig.catch(() => (siteConfig = null));
  }
  return siteConfig;
}

/** Forgets the shared response (tests). */
export function clearSiteConfig(): void {
  siteConfig = null;
}

/** The API counts the download and redirects to the file, so buttons link here instead of to storage. */
export function downloadUrl(platform: Platform): string {
  return `${baseUrl}/api/v1/public/download/${platform}`;
}

export async function sendContact(body: ContactRequest): Promise<void> {
  await unwrap(api.POST("/api/v1/public/contact", { body }));
}

export { ApiError };
