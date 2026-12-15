import { Link } from 'react-router-dom';
import { Compass } from 'lucide-react';

export function NotFoundPage() { return <div className="state-page"><div className="state-icon"><Compass size={26}/></div><span className="eyebrow">404 · PAGE NOT FOUND</span><h1>We couldn’t find that page.</h1><p>The address may be incomplete or the page may have moved.</p><Link className="button button-primary" to="/">Return home</Link></div>; }
