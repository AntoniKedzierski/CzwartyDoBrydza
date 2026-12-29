import { useState } from 'react';
import type { SystemDetails } from '@/api/models';
import { CheckIcon, CloseIcon } from '@/components/icons';
import { Button, Dialog, Field, TextArea, TextBoxField } from '@/ui';

interface SystemDetailsDialogProps {
  details: SystemDetails | null | undefined;
  /** Trafia do edytowanego systemu; na serwer idzie razem z nim, przyciskiem „Zapisz” na pasku. */
  onChange: (details: SystemDetails) => void;
  onClose: () => void;
}

/** Ustalenia, na które nie ma miejsca w drzewie odzywek. Pokazuje je podsumowanie systemu. */
export function SystemDetailsDialog({ details, onChange, onClose }: SystemDetailsDialogProps) {
  const [responses, setResponses] = useState(details?.responses ?? '');
  const [leads, setLeads] = useState(details?.leads ?? '');
  const [discards, setDiscards] = useState(details?.discards ?? '');

  const submit = () => {
    onChange({ responses, leads, discards });
    onClose();
  };

  return (
    <Dialog
      title="Szczegóły systemu"
      onClose={onClose}
      actions={
        <>
          <Button size="small" icon={CloseIcon} onClick={onClose}>Anuluj</Button>
          <Button size="small" icon={CheckIcon} variant="primary" onClick={submit}>Gotowe</Button>
        </>
      }
    >
      <Field label="Odpowiedzi" hint="Jedno ustalenie w wierszu. To, co stoi przed dwukropkiem, jest jego nazwą.">
        <TextArea value={responses} placeholder="Czwarty kolor: forsuje" autoFocus onChange={setResponses} />
      </Field>
      <TextBoxField label="Wist" value={leads} placeholder="odmienny" onChange={setLeads} onSubmit={submit} />
      <TextBoxField label="Zrzutki" value={discards} placeholder="ilościowe" onChange={setDiscards} onSubmit={submit} />
    </Dialog>
  );
}
