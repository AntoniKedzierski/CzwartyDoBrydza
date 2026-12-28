import { Link } from 'react-router-dom';
import { appRoot } from '@/appRoot';

export function NotFoundPage() {
  return (
    <div className="home">
      <h1>Nie znaleziono strony</h1>
      <Link to={appRoot} className="back-link">← Wróć do narzędzi</Link>
    </div>
  );
}
