interface DetailField {
  key: string;
  value: string;
  state?: string;
}

export const selected = $state({
  kind: '',
  name: '',
  note: '',
  href: '',
  fields: [] as DetailField[]
});
