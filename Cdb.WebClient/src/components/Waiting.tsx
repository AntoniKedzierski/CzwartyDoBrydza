import './Waiting.css';

/**
 * That the table is waiting on somebody else, said the same way everywhere: a turning ring and a slow pulse, so it reads as
 * something in progress rather than as a sentence that happens to be sitting there.
 */
export function Waiting({ children }: { children: React.ReactNode }) {
  return (
    <span className="waiting" role="status">
      <span className="waiting-ring" aria-hidden="true" />
      <span>{children}…</span>
    </span>
  );
}
