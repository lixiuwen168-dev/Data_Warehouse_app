import { ArrowRight, Boxes, ClipboardCheck, PackageCheck, ShieldCheck, Truck } from 'lucide-react';
import { Link } from 'react-router-dom';

const features = [
  { icon: ClipboardCheck, title: 'Purchase orders', text: 'Create, review, and follow orders from draft through delivery.' },
  { icon: PackageCheck, title: 'Goods receiving', text: 'Record deliveries and keep each order’s progress visible.' },
  { icon: Boxes, title: 'Live inventory', text: 'See stock quantities and capacity as warehouse activity is recorded.' },
  { icon: ShieldCheck, title: 'Role-based access', text: 'Each account sees the actions and records allowed for its role.' },
];

const steps = ['Order', 'Approve', 'Receive', 'Stock updates'];

export function LandingPage() {
  return <div className="landing-page">
    <header className="landing-nav"><Link to="/" className="wordmark"><span className="brand-symbol">W</span><span>Warehouse<span className="wordmark-sub">PURCHASING MANAGEMENT</span></span></Link><Link className="button button-primary landing-signin" to="/login">Sign in <ArrowRight size={16} /></Link></header>
    <main>
      <section className="hero-section"><div className="hero-copy"><span className="eyebrow"><i className="eyebrow-dot" /> INVENTORY • PURCHASING • RECEIVING</span><h1>Warehouse Purchasing Management</h1><p>Bring purchasing and warehouse operations together. Track each order, receipt, and stock movement with a clear view of what happens next.</p><Link className="button button-primary hero-cta" to="/login">Sign in to your workspace <ArrowRight size={17} /></Link><div className="hero-meta"><span><span className="hero-check">✓</span> Clear order visibility</span><span><span className="hero-check">✓</span> Connected stock records</span></div></div>
        <div className="hero-visual" aria-label="Illustration of warehouse inventory and order status"><div className="visual-glow"/><div className="visual-card visual-main"><div className="visual-card-top"><span>Warehouse overview</span><span className="visual-live"><i/> LIVE</span></div><div className="visual-bars"><span/><span/><span/><span/><span/><span/><span/></div><div className="visual-labels"><span>MON</span><span>TUE</span><span>WED</span><span>THU</span><span>FRI</span><span>SAT</span><span>SUN</span></div><div className="visual-divider"/><div className="visual-stat"><span className="visual-stat-icon"><Boxes size={18}/></span><span><strong>Stock in motion</strong><small>Purchase orders and receipts</small></span><span className="visual-stat-value">↗</span></div></div><div className="visual-float float-top"><span className="float-icon amber"><ClipboardCheck size={17}/></span><span><small>Orders approved</small><strong>Ready to receive</strong></span><span className="float-check">✓</span></div><div className="visual-float float-bottom"><span className="float-icon green"><PackageCheck size={17}/></span><span><small>Inventory</small><strong>Updated on receipt</strong></span></div></div>
      </section>
      <section className="features-section"><div className="section-title"><span className="eyebrow">ONE CONNECTED WORKFLOW</span><h2>Tools for every warehouse step</h2><p>Follow the purchasing journey with shared information and role-aware access.</p></div><div className="feature-grid">{features.map(({ icon: Icon, title, text }, index) => <article className="feature-card" key={title}><div className={`feature-icon feature-tone-${index}`}><Icon size={21}/></div><h3>{title}</h3><p>{text}</p><span className="feature-index">0{index + 1}</span></article>)}</div></section>
      <section className="flow-section"><div className="section-title"><span className="eyebrow">FROM REQUEST TO READY</span><h2>A clear path from order to stock</h2></div><div className="flow-track">{steps.map((step, index) => <div className="flow-step" key={step}><div className={`flow-number ${index === steps.length - 1 ? 'flow-final' : ''}`}>{index === 3 ? <Boxes size={20}/> : `0${index + 1}`}</div><strong>{step}</strong>{index < steps.length - 1 && <ArrowRight className="flow-arrow" size={18}/>}</div>)}</div><div className="flow-caption"><Truck size={17}/> Every completed receipt contributes to a clearer inventory view.</div></section>
    </main>
    <footer className="landing-footer"><Link to="/" className="wordmark footer-brand"><span className="brand-symbol">W</span><span>Warehouse<span className="wordmark-sub">PURCHASING MANAGEMENT</span></span></Link><p>Warehouse Purchasing Management<br/><span>Course name placeholder · Student name placeholder</span></p><span className="footer-year">WAREHOUSE OPERATIONS</span></footer>
  </div>;
}
