import type { Session } from "@supabase/supabase-js";
import { useQueryClient } from "@tanstack/react-query";
import { createContext, useCallback, useContext, useEffect, useState, type ReactNode } from "react";
import { ApiError, api, unwrap, type Me } from "./api";
import { supabase } from "./supabase";

export type AuthStatus = "loading" | "signedOut" | "noAccess" | "ready";

interface AuthValue {
  status: AuthStatus;
  me: Me | null;
  error: string | null;
  /** True while `/me` is retried because the hosted API is starting (it sleeps when idle). */
  waking: boolean;
  signIn: (email: string, password: string) => Promise<void>;
  signOut: () => Promise<void>;
  can: (permission: string) => boolean;
}

const AuthContext = createContext<AuthValue | null>(null);

/** How long to keep retrying while the API wakes up (Render's free plan can take about a minute). */
const WAKE_LIMIT_MS = 90_000;
const WAKE_RETRY_MS = 3_000;

/** No answer, or the host's "starting" answers: worth retrying, unlike 401/403. */
function isWaking(e: unknown): boolean {
  return e instanceof ApiError && (e.code === "network" || e.status === 502 || e.status === 503 || e.status === 504);
}

async function fetchMe(onWaking: (waking: boolean) => void): Promise<Me> {
  const started = Date.now();
  for (;;) {
    try {
      return await unwrap(api.GET("/api/v1/me"));
    } catch (e) {
      if (!isWaking(e) || Date.now() - started > WAKE_LIMIT_MS) throw e;
      onWaking(true);
      await new Promise((resolve) => setTimeout(resolve, WAKE_RETRY_MS));
    }
  }
}

/**
 * Supabase handles the session; the API decides access. A user is let in only when `/me`
 * returns at least one admin permission (roles are never read from the JWT).
 */
export function AuthProvider({ children }: { children: ReactNode }) {
  const queryClient = useQueryClient();
  const [status, setStatus] = useState<AuthStatus>("loading");
  const [me, setMe] = useState<Me | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [waking, setWaking] = useState(false);

  const loadMe = useCallback(async (session: Session | null) => {
    if (!session) {
      setMe(null);
      setStatus("signedOut");
      return;
    }
    try {
      const profile = await fetchMe(setWaking);
      setMe(profile);
      setStatus(profile.permissions.length > 0 ? "ready" : "noAccess");
      setError(null);
    } catch (e) {
      const code = e instanceof ApiError ? e.code : "generic";
      setError(code);
      setMe(null);
      setStatus(code === "network" ? "signedOut" : "noAccess");
      if (code === "account_disabled" || code === "account_not_found") await supabase.auth.signOut();
    } finally {
      setWaking(false);
    }
  }, []);

  useEffect(() => {
    supabase.auth.getSession().then(({ data }) => loadMe(data.session));
    const { data } = supabase.auth.onAuthStateChange((event, session) => {
      if (event === "SIGNED_IN" || event === "SIGNED_OUT") void loadMe(session);
    });
    return () => data.subscription.unsubscribe();
  }, [loadMe]);

  const signIn = async (email: string, password: string) => {
    setError(null);
    const { error: authError } = await supabase.auth.signInWithPassword({ email: email.trim(), password });
    if (authError) {
      setError(authError.code === "invalid_credentials" ? "invalid" : authError.message);
      throw authError;
    }
  };

  const signOut = async () => {
    await supabase.auth.signOut();
    queryClient.clear();
  };

  const can = (permission: string) => me?.permissions.includes(permission) ?? false;

  return <AuthContext.Provider value={{ status, me, error, waking, signIn, signOut, can }}>{children}</AuthContext.Provider>;
}

export function useAuth(): AuthValue {
  const value = useContext(AuthContext);
  if (!value) throw new Error("useAuth must be used inside AuthProvider");
  return value;
}
