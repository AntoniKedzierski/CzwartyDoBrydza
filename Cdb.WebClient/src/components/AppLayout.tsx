import { useEffect, useRef, useState } from 'react';
import { Link, Outlet, useLocation, useNavigate } from 'react-router-dom';
import { appRoot } from '@/appRoot';
import { useAuth } from '@/auth/useAuth';
import { duoRoute } from '@/features/duoPractice/route';
import { trioRoute } from '@/features/trio/route';
import { useRealtime } from '@/realtime/useRealtime';
import { Button } from '@/ui';
import { CheckIcon, CloseIcon, TableIcon } from './icons';
import { AccountMenu } from './AccountMenu';
import { AppDrawer } from './AppDrawer';
import { FriendsMenu } from './FriendsMenu';
import { ToolNav } from './ToolNav';
import { useFitsOnOneRow } from './useFitsOnOneRow';
import { useMediaQuery } from './useMediaQuery';
import './AppLayout.css';

/**
 * The bar every signed in page sits under, and the one place table invitations can appear.
 */
/*
 * Shared rather than per page because an invitation has to reach whoever it was sent to wherever he happens to be - sitting in
 * the Bidding Browser is no reason to miss it - and because the hub connection behind it must outlive any single view.
 */
export function AppLayout() {
  const { user } = useAuth();
  const { invitations, acceptTableInvitation, declineTableInvitation, table, notice } = useRealtime();
  const { trioInvitations, acceptTrioInvitation, declineTrioInvitation, trio } = useRealtime();
  const navigate = useNavigate();
  const location = useLocation();
  const [error, setError] = useState<string | null>(null);
  const bar = useRef<HTMLElement>(null);

  // Whether the bar can still line its controls up. Measured, so adding a tool moves the answer on its own.
  const fits = useFitsOnOneRow(bar);

  /*
   * Below this the bar stops being a bar with things folded into it and becomes a brand with a drawer behind it.
   *
   * A measurement answers how many tabs fit; it cannot answer that a phone wants the account and the friends somewhere
   * other than the top right corner, which is a decision about the layout rather than about the width of a word.
   */
  const narrow = useMediaQuery('(max-width: 720px)');

  // Sitting down happens on the server, so the client follows the table rather than the other way round: whoever accepts is
  // taken to it, and so is the host the moment his invitation is answered.
  useEffect(() => {
    if (table !== null && location.pathname !== duoRoute) {
      void navigate(duoRoute);
    }
  }, [table, location.pathname, navigate]);

  const answer = (operation: Promise<unknown>) => {
    setError(null);
    operation.catch((reason: unknown) => setError(reason instanceof Error ? reason.message : String(reason)));
  };

  return (
    <div className="app-shell">
      <header className="app-bar" ref={bar}>
        {/* Everything else in the bar is behind this one, and the brand beside it is what is left. */}
        {narrow ? <AppDrawer user={user} /> : null}

        <Link to={appRoot} className="app-brand">
          <img src={`${appRoot}/images/logo-small.svg`} alt="" />
          <span>Czwarty do brydża</span>
        </Link>

        {narrow ? null : (
          <>
            {/* The tabs give way first: the account and the invitations have to stay reachable, and they are the narrower two. */}
            <ToolNav collapsed={!fits} />

            <div className="app-bar-right">
              <FriendsMenu />
              {user === null ? null : <AccountMenu user={user} />}
            </div>
          </>
        )}
      </header>

      {invitations.map((invitation) => (
        <Invitation
          key={invitation.id}
          onAccept={() => answer(acceptTableInvitation(invitation.id))}
          onDecline={() => answer(declineTableInvitation(invitation.id))}
        >
          <strong>{invitation.fromName}</strong> zaprasza cię do wspólnego ćwiczenia licytacji.
          <small>
            {invitation.systemName}
            {/* A defence is practised against the opponents' opening, so "every opening" would misread it. */}
            {invitation.defenceLabel
              ? ` · obrona: ${invitation.defenceLabel}`
              : invitation.openingLabel === null || invitation.openingLabel === undefined ? ' · wszystkie otwarcia' : ` · ${invitation.openingLabel}`}
            {invitation.settings.convention ? ` · konwencja: ${invitation.settings.convention}` : null}
          </small>
        </Invitation>
      ))}

      {trioInvitations.map((invitation) => (
        <Invitation
          key={invitation.id}
          onAccept={() => answer(acceptTrioInvitation(invitation.id).then(() => navigate(trioRoute)))}
          onDecline={() => answer(declineTrioInvitation(invitation.id))}
        >
          <strong>{invitation.fromName}</strong> zaprasza cię do gry w trójkę.
          <small>Liczba rozdań: {invitation.rounds}</small>
        </Invitation>
      ))}

      {/* That table outlives a look at another page, so it only has to offer a way back. */}
      {trio === null || location.pathname === trioRoute ? null : (
        <div className="app-invitation">
          <div>Siedzisz przy stole gry w trójkę.</div>
          <div className="app-invitation-actions">
            <Button icon={TableIcon} onClick={() => void navigate(trioRoute)}>Wróć do stołu</Button>
          </div>
        </div>
      )}

      {/* A remark that belongs to no page - an invitation turned down, say. The table page shows its own, so it is left alone. */}
      {error === null && (notice === null || location.pathname === duoRoute) ? null : (
        <div className="app-notice">{error ?? notice}</div>
      )}

      <Outlet />
    </div>
  );
}

/** One strip under the bar: who asks for what, and the two answers. */
function Invitation({ onAccept, onDecline, children }: { onAccept: () => void; onDecline: () => void; children: React.ReactNode }) {
  return (
    <div className="app-invitation">
      <div>{children}</div>
      <div className="app-invitation-actions">
        <Button variant="primary" icon={CheckIcon} onClick={onAccept}>Dołącz</Button>
        <Button icon={CloseIcon} onClick={onDecline}>Odrzuć</Button>
      </div>
    </div>
  );
}
