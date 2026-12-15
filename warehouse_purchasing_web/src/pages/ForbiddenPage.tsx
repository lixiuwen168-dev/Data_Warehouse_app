import { Link } from 'react-router-dom';
import { ShieldX } from 'lucide-react';

export function ForbiddenPage() { return <div className="state-page"><div className="state-icon"><ShieldX size={26}/></div><span className="eyebrow">403 · ACCESS RESTRICTED</span><h1>403 Not allowed</h1><p>Your role does not have read permission for this page.</p><Link className="button button-primary" to="/dashboard">Back to dashboard</Link></div>; }
