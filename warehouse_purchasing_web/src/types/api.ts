export type FieldKind = 'text' | 'int' | 'num' | 'date' | 'select' | 'enum' | 'bool' | 'password' | string;

export interface EntityField {
  c: string;
  label: string;
  kind: FieldKind;
  ref: string | null;
  req: boolean;
  options: string[] | null;
}

export interface EntityMeta {
  name: string;
  pk: string[];
  ro: string[];
  fields: EntityField[];
}

export interface Permission {
  c: boolean;
  r: boolean;
  u: boolean;
  d: boolean;
  own?: boolean;
}

export interface Metadata {
  entities: EntityMeta[];
  perms: Record<string, Permission>;
}

export type Row = Record<string, unknown>;

export interface PageResult {
  rows: Row[];
  total: number;
  page: number;
  size: number;
}

export interface LoginResult {
  token: string;
  user: string;
  role: string;
}

export const entityLabel = (name: string) => name
  .split('_')
  .map((part) => part[0]?.toUpperCase() + part.slice(1))
  .join(' ');

export const formatCell = (value: unknown): string => {
  if (value === null || value === undefined || value === '') return '—';
  if (typeof value === 'boolean') return value ? 'Yes' : 'No';
  if (typeof value === 'object') return JSON.stringify(value);
  return String(value);
};

export const entityKey = (entity: EntityMeta, row: Row) =>
  entity.pk.map((key) => String(row[key] ?? '')).join('~');
