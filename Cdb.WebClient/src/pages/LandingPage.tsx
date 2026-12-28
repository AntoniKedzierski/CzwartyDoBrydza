import { Navigate } from 'react-router-dom';
import { appRoot } from '@/appRoot';
import { useAuth } from '@/auth/useAuth';

/** Holds the place of the landing page. Until there is one, "/" leads into the application, or to signing in to it. */
export function LandingPage() {
  const { user, loading } = useAuth();

  if (loading) {
    return <div className="auth-pending">Sprawdzam sesję…</div>;
  }

  return <Navigate to={user === null ? '/login' : appRoot} replace />;
}
