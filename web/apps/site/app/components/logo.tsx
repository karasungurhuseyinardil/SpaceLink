/** The SpaceLink mark (two linked screens), the same image the apps use (client/assets/images/logo.png). */
export function Logo({ className }: { className?: string }) {
  return <img src="/logo.png" alt="" width={512} height={512} className={className} aria-hidden="true" />;
}
