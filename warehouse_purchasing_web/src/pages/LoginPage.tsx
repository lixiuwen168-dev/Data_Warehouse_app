import { useState } from 'react';
import { zodResolver } from '@hookform/resolvers/zod';
import { ArrowLeft, Eye, EyeOff, LockKeyhole, Warehouse } from 'lucide-react';
import { useForm } from 'react-hook-form';
import { Link, Navigate, useLocation, useNavigate } from 'react-router-dom';
import { z } from 'zod';
import { useAuth } from '../auth/AuthContext';

const schema = z.object({ username: z.string().min(1, 'Enter your username.'), password: z.string().min(1, 'Enter your password.') });
type Credentials = z.infer<typeof schema>;

export function LoginPage() {
  const { token, login } = useAuth();
  const [showPassword, setShowPassword] = useState(false);
  const [serverError, setServerError] = useState('');
  const navigate = useNavigate();
  const location = useLocation();
  const form = useForm<Credentials>({ resolver: zodResolver(schema), defaultValues: { username: '', password: '' } });
  if (token) return <Navigate to="/dashboard" replace />;

  const submit = async (values: Credentials) => {
    setServerError('');
    try {
      await login(values.username.trim(), values.password);
      const from = (location.state as { from?: { pathname?: string } } | null)?.from?.pathname;
      navigate(from || '/dashboard', { replace: true });
    } catch (error) { setServerError((error as Error).message); }
  };

  return <main className="login-screen"><Link to="/" className="login-back"><ArrowLeft size={16}/> Back to home</Link><section className="login-layout"><div className="login-aside"><div className="login-aside-brand"><span className="brand-symbol brand-symbol-dark"><Warehouse size={21}/></span><span>WAREHOUSE OPERATIONS</span></div><div className="login-aside-copy"><span className="eyebrow">YOUR WORKSPACE, CONNECTED</span><h1>Purchasing and inventory, in sync.</h1><p>One place to follow orders, receiving, and stock movement across your warehouse.</p></div><div className="login-aside-flow"><span>ORDER</span><i/><span>RECEIVE</span><i/><span>STOCK</span></div></div><div className="login-main"><form className="login-card" onSubmit={form.handleSubmit(submit)} noValidate><span className="login-mobile-icon"><Warehouse size={21}/></span><span className="eyebrow">WELCOME BACK</span><h2>Sign in</h2><p className="login-intro">Enter your account details to continue to the dashboard.</p>
    <div className="form-field"><label htmlFor="username">Username</label><input id="username" autoComplete="username" placeholder="Your username" {...form.register('username')}/>{form.formState.errors.username && <span className="field-error">{form.formState.errors.username.message}</span>}</div>
    <div className="form-field"><label htmlFor="password">Password</label><div className="password-wrap"><input id="password" type={showPassword ? 'text' : 'password'} autoComplete="current-password" placeholder="Your password" {...form.register('password')}/><button type="button" className="password-toggle" onClick={() => setShowPassword((value) => !value)} aria-label={showPassword ? 'Hide password' : 'Show password'}>{showPassword ? <EyeOff size={17}/> : <Eye size={17}/>}</button></div>{form.formState.errors.password && <span className="field-error">{form.formState.errors.password.message}</span>}</div>
    {serverError && <div className="alert alert-error" role="alert">{serverError}</div>}<button className="button button-primary login-button" type="submit" disabled={form.formState.isSubmitting}>{form.formState.isSubmitting ? <><span className="spinner spinner-light"/> Signing in…</> : <><LockKeyhole size={16}/> Sign in</>}</button><p className="login-help">If you need an account, contact your administrator.</p></form></div></section></main>;
}
