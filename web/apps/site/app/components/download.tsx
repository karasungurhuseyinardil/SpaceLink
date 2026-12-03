import { Button, Card, Skeleton, buttonClass, cn } from "@spacelink/ui";
import { AlertTriangle, Download, Monitor, Smartphone } from "lucide-react";
import { useCallback, useEffect, useState } from "react";
import { format, useI18n } from "../i18n";
import { type Platform, type Release, type SiteConfig, downloadUrl, fetchSiteConfig } from "../lib/api";

type State = { kind: "loading" } | { kind: "ready"; config: SiteConfig } | { kind: "error" };

const PLATFORMS: { key: Platform; Icon: typeof Monitor }[] = [
  { key: "windows", Icon: Monitor },
  { key: "android", Icon: Smartphone },
];

/** Loads the site configuration (releases, announcements, switches) once per page view. */
export function useSiteConfig() {
  const [state, setState] = useState<State>({ kind: "loading" });
  const load = useCallback((retry = false) => {
    setState({ kind: "loading" });
    fetchSiteConfig(retry)
      .then((config) => setState({ kind: "ready", config }))
      .catch(() => setState({ kind: "error" }));
  }, []);
  useEffect(() => load(), [load]);
  return { state, reload: () => load(true) };
}

/** Download area backed by the API (`/public/site-config`). Rendered client-side so it is always current. */
export function DownloadSection() {
  const { t } = useI18n();
  const { state, reload } = useSiteConfig();

  return (
    <section id="download" className="mx-auto max-w-6xl scroll-mt-24 px-4 py-20 sm:px-6">
      <div className="mx-auto mb-10 max-w-2xl text-center">
        <h2 className="text-3xl font-bold tracking-tight sm:text-4xl">{t.download.title}</h2>
        <p className="mt-4 text-lg text-muted">{t.download.body}</p>
      </div>

      {state.kind === "error" && (
        <div className="mb-6 flex flex-wrap items-center justify-center gap-3 text-sm text-danger" role="alert">
          {t.download.error}
          <Button size="sm" variant="secondary" onClick={reload}>↻</Button>
        </div>
      )}
      {state.kind === "ready" && !state.config.downloadsEnabled && (
        <p className="mb-6 text-center text-sm text-warning" role="status">{t.download.paused}</p>
      )}

      <div className="grid gap-6 md:grid-cols-2">
        {PLATFORMS.map(({ key, Icon }) => (
          <PlatformCard
            key={key}
            platform={key}
            Icon={Icon}
            loading={state.kind === "loading"}
            enabled={state.kind === "ready" && state.config.downloadsEnabled}
            release={state.kind === "ready" ? (state.config.releases.find((r) => r.platform === key) ?? null) : null}
          />
        ))}
      </div>
    </section>
  );
}

function PlatformCard({ platform, Icon, loading, enabled, release }: {
  platform: Platform;
  Icon: typeof Monitor;
  loading: boolean;
  enabled: boolean;
  release: Release | null;
}) {
  const { t, lang } = useI18n();
  const notes = release ? releaseNotesFor(release, lang) : null;
  const text = t.download.platforms[platform];
  const available = enabled && release !== null;

  return (
    <Card className="relative flex flex-col overflow-hidden p-8">
      <div className="pointer-events-none absolute -right-20 -top-20 size-64 rounded-full bg-primary/12 blur-3xl" aria-hidden />
      <div className="relative flex items-center gap-4">
        <div className="inline-flex size-12 items-center justify-center rounded-md bg-primary/12 text-primary">
          <Icon className="size-6" aria-hidden />
        </div>
        <div>
          <h3 className="text-lg font-semibold">{text.name}</h3>
          <p className="text-sm text-muted">{text.requirement}</p>
        </div>
      </div>

      <div className="relative mt-6 min-h-16 flex-1 text-sm text-muted" aria-live="polite">
        {loading && (
          <div className="space-y-2" role="status" aria-label={t.download.loading}>
            <Skeleton className="h-4 w-48" />
            <Skeleton className="h-4 w-32" />
          </div>
        )}
        {!loading && !release && <p>{t.download.unavailable}</p>}
        {release && (
          <>
            <p className="font-mono">
              {format(t.download.version, { version: release.version, build: release.buildNumber })}
              {release.fileSizeBytes ? ` · ${format(t.download.size, { size: (release.fileSizeBytes / 1048576).toFixed(1) })}` : ""}
            </p>
            {release.sha256 && (
              <p className="mt-2 break-all font-mono text-xs">
                <span className="text-fg">{t.download.sha}</span> {release.sha256}
              </p>
            )}
            {notes && (
              <details className="mt-3">
                <summary className="cursor-pointer text-fg">{t.download.notes}</summary>
                <p className="mt-2 whitespace-pre-line">{notes}</p>
              </details>
            )}
          </>
        )}
      </div>

      <div className="relative mt-6">
        {available ? (
          <a href={downloadUrl(platform)} className={cn(buttonClass("primary", "lg"), "w-full")} rel="nofollow noopener">
            <Download className="size-5" aria-hidden />
            {text.button}
          </a>
        ) : (
          <span className={buttonClass("secondary", "lg", "pointer-events-none w-full opacity-50")} aria-disabled="true">
            <Download className="size-5" aria-hidden />
            {text.button}
          </span>
        )}
        <p className="mt-3 flex gap-2 text-xs text-muted">
          <AlertTriangle className="mt-0.5 size-3.5 shrink-0" aria-hidden />
          {text.note}
        </p>
      </div>
    </Card>
  );
}

/** Maintenance notice and active website announcements, above the page. */
export function AnnouncementBar() {
  const { t } = useI18n();
  const { state } = useSiteConfig();
  if (state.kind !== "ready") return null;
  const { maintenanceMode, announcements } = state.config;
  if (!maintenanceMode && announcements.length === 0) return null;
  return (
    <div className="border-b border-line" role="region" aria-label="Announcements">
      {maintenanceMode && <p className="bg-warning/12 px-4 py-2 text-center text-sm font-medium text-warning">{t.maintenance}</p>}
      {announcements.map((a) => (
        <div
          key={a.id}
          className={cn(
            "px-4 py-2 text-center text-sm",
            a.level === "critical" ? "bg-danger/12 text-danger" : a.level === "warning" ? "bg-warning/12 text-warning" : "bg-primary/10 text-fg",
          )}
        >
          <strong className="font-semibold">{a.title}</strong> <span className="text-muted">— {a.body}</span>
        </div>
      ))}
    </div>
  );
}

/** Release notes in the page language; falls back to the other language when only one was written. */
export function releaseNotesFor(release: Pick<Release, "releaseNotes" | "releaseNotesEn">, lang: "en" | "tr"): string | null {
  const [first, second] = lang === "en" ? [release.releaseNotesEn, release.releaseNotes] : [release.releaseNotes, release.releaseNotesEn];
  return first?.trim() || second?.trim() || null;
}
