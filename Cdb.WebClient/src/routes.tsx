import type { RouteObject } from 'react-router-dom';
import { appRoot } from '@/appRoot';
import { RequireAuth } from '@/auth/RequireAuth';
import { AppLayout } from '@/components/AppLayout';
import { BiddingBrowserPage } from '@/features/biddingBrowser/pages/BiddingBrowserPage';
import { GeneratorPage } from '@/features/biddingBrowser/pages/GeneratorPage';
import { ManageSystemsPage } from '@/features/biddingBrowser/pages/ManageSystemsPage';
import { DealAnalyzerPage } from '@/features/dealAnalyzer/pages/DealAnalyzerPage';
import { analyzerRoute } from '@/features/dealAnalyzer/route';
import { DuoPracticePage } from '@/features/duoPractice/pages/DuoPracticePage';
import { duoRoute } from '@/features/duoPractice/route';
import { PracticePage } from '@/features/practice/pages/PracticePage';
import { SavedDealsPage } from '@/features/savedDeals/SavedDealsPage';
import { SharedDealsPage } from '@/features/savedDeals/SharedDealsPage';
import { SimulationPage } from '@/features/simulation/pages/SimulationPage';
import { TrioPage } from '@/features/trio/pages/TrioPage';
import { trioRoute } from '@/features/trio/route';
import { AccountPage } from '@/pages/AccountPage';
import { HomePage } from '@/pages/HomePage';
import { LandingPage } from '@/pages/LandingPage';
import { LoginPage } from '@/pages/LoginPage';
import { NotFoundPage } from '@/pages/NotFoundPage';

/**
 * Declared as data rather than as `<Routes>` elements so the application runs on a data router, which is what lets a page
 * block a navigation it is not ready for - the Bidding Browser uses it to hold on to unsaved edits, and the two-player table
 * to warn that leaving ends the session.
 */
/*
 * Every signed in page hangs off one layout route. That layout owns the top bar, and therefore the friends dropdown and the
 * table invitations, which have to be reachable from wherever the user happens to be.
 */
export const routes: RouteObject[] = [
  { path: '/', element: <LandingPage /> },
  { path: '/login', element: <LoginPage /> },
  {
    element: <RequireAuth><AppLayout /></RequireAuth>,
    children: [
      { path: appRoot, element: <HomePage /> },
      { path: `${appRoot}/account`, element: <AccountPage /> },
      { path: `${appRoot}/account/deals`, element: <SavedDealsPage /> },
      { path: `${appRoot}/account/deals/shared`, element: <SharedDealsPage /> },
      { path: `${appRoot}/tools/bidding-browser`, element: <BiddingBrowserPage /> },
      { path: `${appRoot}/tools/bidding-browser/systems`, element: <ManageSystemsPage /> },
      { path: `${appRoot}/tools/bidding-browser/generator`, element: <GeneratorPage /> },
      { path: `${appRoot}/tools/simulation`, element: <SimulationPage /> },
      { path: `${appRoot}/tools/practice`, element: <PracticePage /> },
      { path: duoRoute, element: <DuoPracticePage /> },
      { path: trioRoute, element: <TrioPage /> },
      { path: analyzerRoute, element: <DealAnalyzerPage /> },
      { path: `${analyzerRoute}/:dealId`, element: <DealAnalyzerPage /> },
    ],
  },
  { path: '*', element: <NotFoundPage /> },
];
