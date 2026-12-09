import { useRef, useState } from 'react';
import type { BiddingSystemSummary } from '@/api/models';
import { CheckIcon, DownloadIcon, LayersIcon, PlusIcon, SettingsIcon, UploadIcon } from '@/components/icons';
import { PanelNote, Popup } from '@/ui';
import { toolbarKeep } from '@/components/ToolBar';
import { SystemPicker } from '@/components/SystemPicker';
import './SystemMenu.css';

interface SystemMenuProps {
  /** The system being edited. Read only: a system is named when it is created and keeps that name. */
  systemName: string;
  /** Null for a system that has never been stored - a new one, or one just imported. */
  systemId: string | null;
  savedSystems: BiddingSystemSummary[];
  busy: boolean;
  /** System przychodzi z widoku, w którym edytor stoi, więc tutaj nie wybiera się go. Reszta menu działa jak zawsze. */
  lockedSystem?: boolean;
  onLoad: (id: string) => void;
  onCreate: (name: string) => void;
  onValidate: () => void;
  onGenerator: () => void;
  onImport: (file: File) => void;
  onExport: () => void;
}

/**
 * Everything that is done to a system rather than to a bid: opening one, starting one, checking it, and moving it in and
 * out of a file.
 */
/*
 * All of it used to stand on the bar, where a dozen equally loud controls wrapped into three rows on a narrow window. None
 * of it is used while editing - opening a system happens once a sitting - so it is named once here and read only when
 * somebody comes looking.
 *
 * The name is shown and not offered for editing. Renaming a loaded system is not a thing anybody means to do: the field
 * that allowed it sat on the bar with the caret in it, one keystroke away from silently forking the system under a new
 * name on the next save. A new system is named where naming it is the point - as it is created.
 */
export function SystemMenu(props: SystemMenuProps) {
  const [name, setName] = useState('');
  const file = useRef<HTMLInputElement>(null);

  // Wszystko, co zakłada, wnosi albo wynosi system, jest sprawą widoku, który system wybiera.
  const locked = props.lockedSystem === true;

  const create = () => {
    const trimmed = name.trim();
    if (trimmed === '') {
      return false;
    }

    props.onCreate(trimmed);
    setName('');
    return true;
  };

  // The trigger names what is open. Until something has been opened there is no name to give, and it says what it is instead.
  const label = props.systemId === null ? 'System' : props.systemName;

  // Nazwa otwartego systemu zostaje na pasku na każdej szerokości: sam znak nie powie, co się właśnie edytuje.
  return (
    <Popup label={label} icon={LayersIcon} scroll={false} className={toolbarKeep}>
      {(close) => (
        <>
          <div className="ui-panel-section">
            <p className="system-current">
              <span>Edytujesz</span>
              <strong title={props.systemName}>{props.systemName}</strong>
            </p>

            <SystemPicker
              systems={props.savedSystems}
              systemId={props.systemId ?? ''}
              onSystemId={(id) => { close(); props.onLoad(id); }}
              disabled={props.busy || locked}
              placeholder="Wczytaj system…"
              note={(system) => `${system.bidCount ?? 0}`}
            />

            {props.lockedSystem !== true ? null : (
              <PanelNote>
                System wybierasz w „Ustawieniach” analizy - to ten sam system, którym licytują boty. Tutaj można go tylko
                edytować i sprawdzać.
              </PanelNote>
            )}
          </div>

          <div className="ui-panel-section">
            {/* Enter submits, because the field and the button beside it are one gesture rather than two. */}
            <label className="ui-field">
              <span>Nowy system</span>
              <input
                type="text"
                value={name}
                placeholder="Nazwa"
                disabled={props.busy || locked}
                onChange={(event) => setName(event.target.value)}
                onKeyDown={(event) => {
                  if (event.key === 'Enter') {
                    event.preventDefault();
                    if (create()) {
                      close();
                    }
                  }
                }}
              />
            </label>

            <div className="system-commands">
              <button type="button" className="small" onClick={() => { create(); close(); }} disabled={props.busy || locked || name.trim() === ''}>
                <PlusIcon />
                <span>Utwórz</span>
              </button>
            </div>
          </div>

          <div className="ui-panel-section">
            {/* Commands of one size, in one row. A label wearing a button's clothes was the odd one out of the three. */}
            <div className="system-commands">
              <button type="button" className="small" onClick={() => { close(); props.onValidate(); }} disabled={props.busy}>
                <CheckIcon />
                <span>Sprawdź</span>
              </button>

              <button type="button" className="small" onClick={() => { close(); props.onGenerator(); }}
                disabled={props.busy || props.systemId === null}
                title={props.systemId === null ? 'Zapisz system, żeby układać go z reguł.' : 'Drzewo systemu ułożone z reguł'}
              >
                <SettingsIcon />
                <span>Generator</span>
              </button>

              <button type="button" className="small" onClick={() => { close(); props.onExport(); }} disabled={locked}>
                <DownloadIcon />
                <span>Eksportuj JSON</span>
              </button>

              <button type="button" className="small" onClick={() => file.current?.click()} disabled={locked}>
                <UploadIcon />
                <span>Importuj JSON</span>
              </button>

              {/* The control that actually opens the file dialog. Out of the way but in the accessibility tree, so it keeps its name. */}
              <input
                ref={file}
                type="file"
                className="sr-only"
                accept="application/json,.json"
                aria-label="Wybierz plik JSON do importu"
                onChange={(event) => {
                  const chosen = event.target.files?.[0];
                  if (chosen) {
                    close();
                    props.onImport(chosen);
                  }

                  // Cleared so that importing the same file twice in a row still fires a change.
                  event.target.value = '';
                }}
              />
            </div>
          </div>
        </>
      )}
    </Popup>
  );
}
