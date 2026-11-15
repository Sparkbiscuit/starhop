/** Two decks overlapping: the overlap is the segue. */
export function Logo({ size = 24 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 32 32" className="logo" aria-hidden>
      <defs>
        <linearGradient id="lg-a" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stopColor="oklch(80% 0.15 200)" /><stop offset="1" stopColor="oklch(72% 0.16 265)" /></linearGradient>
        <linearGradient id="lg-b" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stopColor="oklch(82% 0.16 70)" /><stop offset="1" stopColor="oklch(70% 0.19 30)" /></linearGradient>
        <clipPath id="lg-clip"><circle cx="20.5" cy="16" r="9.5" /></clipPath>
      </defs>
      <circle cx="11.5" cy="16" r="9.5" fill="none" stroke="url(#lg-a)" strokeWidth="2.2" />
      <circle cx="20.5" cy="16" r="9.5" fill="none" stroke="url(#lg-b)" strokeWidth="2.2" />
      <circle cx="11.5" cy="16" r="9.5" fill="url(#lg-b)" clipPath="url(#lg-clip)" opacity="0.9" />
    </svg>
  );
}
