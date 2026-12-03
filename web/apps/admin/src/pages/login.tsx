import { Button, Card, Field, Input } from "@spacelink/ui";
import { Eye, EyeOff } from "lucide-react";
import { useEffect, useState, type FormEvent } from "react";
import { useAuth } from "../lib/auth";
import { format, useI18n } from "../lib/i18n";
import { missingConfig } from "../lib/supabase";

export function LoginPage() {
  const { t } = useI18n();
  const { signIn, status, error, waking, signOut } = useAuth();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [busy, setBusy] = useState(false);
  const [showPassword, setShowPassword] = useState(false);
  const [slow, setSlow] = useState(false);

  // The hosted API sleeps when idle (Render free plan); the first sign-in can take up to a minute.
  useEffect(() => {
    if (!busy) return setSlow(false);
    const timer = setTimeout(() => setSlow(true), 4000);
    return () => clearTimeout(timer);
  }, [busy]);

  async function submit(e: FormEvent) {
    e.preventDefault();
    setBusy(true);
    try {
      await signIn(email, password);
    } catch {
      /* message comes from auth context */
    } finally {
      setBusy(false);
    }
  }

  const message =
    status === "noAccess" ? (error === "account_disabled" ? t.login.disabled : t.login.noAccess)
    : error === "invalid" ? t.login.invalid
    : error === "network" ? t.errors.network
    : error ? error
    : null;

  return (
    <main className="flex min-h-dvh items-center justify-center px-4">
      <Card className="w-full max-w-sm p-8">
        <h1 className="text-xl font-bold">{t.login.title}</h1>
        <p className="mt-1 text-sm text-muted">{t.login.subtitle}</p>
        {missingConfig.length > 0 && (
          <p className="mt-4 rounded-md bg-danger/10 px-3 py-2 text-sm text-danger" role="alert">
            {format(t.login.configMissing, { keys: missingConfig.join(", ") })}
          </p>
        )}
        <form onSubmit={submit} className="mt-6 space-y-4">
          <Field label={t.login.email} htmlFor="email">
            <Input id="email" type="email" autoComplete="username" required value={email} onChange={(e) => setEmail(e.target.value)} />
          </Field>
          <Field label={t.login.password} htmlFor="password">
            <div className="relative">
              <Input
                id="password"
                type={showPassword ? "text" : "password"}
                autoComplete="current-password"
                required
                className="pr-11"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
              />
              <button
                type="button"
                className="absolute inset-y-0 right-0 flex w-11 items-center justify-center rounded-r-md text-muted hover:text-fg focus-visible:outline-2 focus-visible:outline-primary"
                aria-label={showPassword ? t.login.hidePassword : t.login.showPassword}
                aria-pressed={showPassword}
                onClick={() => setShowPassword((v) => !v)}
              >
                {showPassword ? <EyeOff className="size-4" aria-hidden /> : <Eye className="size-4" aria-hidden />}
              </button>
            </div>
          </Field>
          {message && !waking && (
            <p className="rounded-md bg-danger/10 px-3 py-2 text-sm text-danger" role="alert">
              {message}
            </p>
          )}
          <Button type="submit" className="w-full" loading={busy || waking}>
            {t.login.submit}
          </Button>
          {(slow || waking) && (
            <p className="text-center text-sm text-muted" role="status">
              {t.login.waking}
            </p>
          )}
          {status === "noAccess" && (
            <Button type="button" variant="ghost" className="w-full" onClick={signOut}>
              {t.nav.signOut}
            </Button>
          )}
        </form>
      </Card>
    </main>
  );
}
