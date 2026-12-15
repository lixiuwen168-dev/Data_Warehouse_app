import { useMemo } from 'react';
import { useQuery } from '@tanstack/react-query';
import { Controller, useForm, type Resolver } from 'react-hook-form';
import { zodResolver } from '@hookform/resolvers/zod';
import { z } from 'zod';
import { getLookup } from '../api/client';
import type { EntityField, EntityMeta, Row } from '../types/api';
import { PageLoading } from './Loading';

type FormValues = Record<string, string | number | boolean | null>;

function makeSchema(fields: EntityField[], editing: boolean) {
  const shape: Record<string, z.ZodTypeAny> = {};
  for (const field of fields) {
    const required = field.req && !(editing && field.kind === 'password');
    if (field.kind === 'bool') shape[field.c] = z.boolean().optional().default(false);
    else if (field.kind === 'int' || field.kind === 'num') {
      const number = z.preprocess((value) => value === '' || value == null ? undefined : Number(value), z.number({ invalid_type_error: `${field.label} must be a number` }));
      shape[field.c] = required ? number : number.optional();
    } else {
      let text = z.string();
      if (required) text = text.min(1, `${field.label} is required`);
      if (field.kind === 'password' && !editing) text = text.min(8, 'Password must be at least 8 characters');
      shape[field.c] = required ? text : text.optional();
    }
  }
  return z.object(shape);
}

function initialValues(meta: EntityMeta, row?: Row, supplied: Row = {}): FormValues {
  const result: FormValues = {};
  for (const field of meta.fields) {
    const value = row?.[field.c] ?? supplied[field.c];
    result[field.c] = value == null ? (field.kind === 'bool' ? false : '') : field.kind === 'bool' ? Boolean(value) : String(value);
  }
  return result;
}

function FieldControl({ field, control, options, error }: {
  field: EntityField; control: ReturnType<typeof useForm<FormValues>>['control']; options?: { id: number | string; label: string }[]; error?: string;
}) {
  const common = { id: field.c, 'aria-invalid': Boolean(error), 'aria-describedby': error ? `${field.c}-error` : undefined };
  if (field.kind === 'bool') return <Controller control={control} name={field.c} render={({ field: input }) => {
    const { value, ...inputProps } = input;
    return <label className="check-field" htmlFor={field.c}>
      <input {...inputProps} {...common} type="checkbox" checked={Boolean(value)} onChange={(event) => input.onChange(event.target.checked)} />{field.label}
    </label>;
  }} />;
  const selectOptions = field.kind === 'select' ? options : field.kind === 'enum' ? field.options?.map((value) => ({ id: value, label: value })) : undefined;
  if (selectOptions) return <Controller control={control} name={field.c} render={({ field: input }) => <select {...input} {...common} value={String(input.value ?? '')}>
    <option value="">Select {field.label.toLowerCase()}</option>{selectOptions.map((option) => <option value={option.id} key={option.id}>{option.label}</option>)}
  </select>} />;
  const type = field.kind === 'password' ? 'password' : field.kind === 'date' ? 'date' : field.kind === 'int' || field.kind === 'num' ? 'number' : 'text';
  return <Controller control={control} name={field.c} render={({ field: input }) => <input {...input} {...common} type={type} step={field.kind === 'num' ? 'any' : undefined} value={String(input.value ?? '')} placeholder={field.label} />} />;
}

export function EntityForm({ meta, row, initial = {}, onSave, onCancel, saving = false }: {
  meta: EntityMeta; row?: Row; initial?: Row; onSave: (values: Row) => void; onCancel: () => void; saving?: boolean;
}) {
  const formSchema = useMemo(() => makeSchema(meta.fields, Boolean(row)), [meta, row]);
  const form = useForm<FormValues>({ resolver: zodResolver(formSchema) as Resolver<FormValues>, defaultValues: initialValues(meta, row, initial) });
  const refs = [...new Set(meta.fields.filter((field) => field.kind === 'select' && field.ref).map((field) => field.ref!))];
  const lookups = useQuery({ queryKey: ['lookups', ...refs], queryFn: async () => {
    const entries = await Promise.all(refs.map(async (ref) => [ref, await getLookup(ref)] as const));
    return Object.fromEntries(entries) as Record<string, { id: number | string; label: string }[]>;
  }, enabled: refs.length > 0, retry: false });
  const errors = form.formState.errors;
  const submit = (values: FormValues) => {
    const output: Row = {};
    for (const field of meta.fields) {
      const value = values[field.c];
      if (value === '' || value === undefined) { if (field.kind !== 'password' || !row) output[field.c] = null; continue; }
      output[field.c] = field.kind === 'int' || field.kind === 'num' ? Number(value) : value;
    }
    onSave(output);
  };
  if (lookups.isLoading) return <div className="modal-backdrop"><div className="panel form-modal"><PageLoading label="Loading form options…" /></div></div>;
  return <div className="modal-backdrop" role="presentation" onMouseDown={(event) => { if (event.target === event.currentTarget) onCancel(); }}>
    <section className="panel form-modal" role="dialog" aria-modal="true" aria-labelledby="form-title">
      <header className="form-modal-head"><div><span className="eyebrow">{row ? 'UPDATE RECORD' : 'NEW RECORD'}</span><h2 id="form-title">{row ? 'Edit' : 'Create'} {meta.name.replaceAll('_', ' ')}</h2></div><button className="icon-button" onClick={onCancel} aria-label="Close form">×</button></header>
      {lookups.isError && <div className="alert alert-error" role="alert">{(lookups.error as Error).message}</div>}
      <form onSubmit={form.handleSubmit(submit)} noValidate>
        <div className="form-grid">{meta.fields.filter((field) => row
          ? !meta.pk.includes(field.c) || field.kind === 'enum' || field.kind === 'bool'
          : !meta.pk.includes(field.c) || meta.pk.length > 1 || field.kind === 'enum' || field.kind === 'bool'
        ).filter((field) => !row || !meta.ro.includes(field.c)).map((field) => {
          const message = errors[field.c]?.message;
          return <div className={`form-field ${field.kind === 'bool' ? 'form-field-check' : ''}`} key={field.c}>
            {field.kind !== 'bool' && <label htmlFor={field.c}>{field.label}{field.req && !(row && field.kind === 'password') && <span className="required"> *</span>}</label>}
            <FieldControl field={field} control={form.control} options={field.ref ? lookups.data?.[field.ref] : undefined} error={typeof message === 'string' ? message : undefined} />
            {typeof message === 'string' && <span className="field-error" id={`${field.c}-error`}>{message}</span>}
          </div>;
        })}</div>
        <footer className="form-actions"><button type="button" className="button button-secondary" onClick={onCancel}>Cancel</button><button type="submit" className="button button-primary" disabled={saving}>{saving ? 'Saving…' : row ? 'Save changes' : 'Create record'}</button></footer>
      </form>
    </section>
  </div>;
}
