import { useEffect, useMemo, useState } from 'react';
import { useBlocker, useNavigate, useSearchParams } from 'react-router-dom';
import { generateBiddingSystem, getBiddingSystem, saveBiddingSystem } from '@/api/biddingSystems';
import { toNumber, type BiddingSystem, type BidNode, type GenerateSystemResponse, type NumberRange, type RuleBid, type RuleBidKind, type RuleSection, type SuitSet, type SystemRule } from '@/api/models';
import { appRoot } from '@/appRoot';
import { BackIcon, PlusIcon, SettingsIcon, TrashIcon } from '@/components/icons';
import { ToolBar, toolbarKeep, toolbarKeepLonger } from '@/components/ToolBar';
import { Button, CheckBox, ComboBox, ConfirmDialog, Field, MenuPopup, MenuRow, TextBox } from '@/ui';
import { UnsavedChangesPrompt } from '../components/UnsavedChangesPrompt';
import { newNodeId } from '../model';
import './GeneratorPage.css';

type RangeKey = 'pointsRange' | 'bidSuitRange' | 'partnerSuitRange' | 'opponentSuitRange' | 'otherSuitsRange';
type FlagKey = 'higherFirst' | 'oneRoundForcing' | 'gameForcing' | 'signOff' | 'settlesColor';

const sections: { section: RuleSection; label: string }[] = [
  { section: 'Opening', label: 'Otwarcie' },
  { section: 'Response', label: 'Odpowiedź' },
  { section: 'Defence', label: 'Obrona' },
  { section: 'InterjectedResponse', label: 'Odpowiedź po wtrąceniu' },
];

const kindLabels: Record<RuleBidKind, string> = { Suit: 'Kolor', NoTrump: 'Bez atu', Raise: 'Podniesienie', Double: 'Kontra', Redouble: 'Rekontra' };

const suitLabels: Record<SuitSet, string> = { Any: 'Dowolny', Majors: 'Starszy', Minors: 'Młodszy', Clubs: 'Trefle', Diamonds: 'Kara', Hearts: 'Kiery', Spades: 'Piki' };

const rangeLabels: Record<RangeKey, string> = {
  pointsRange: 'Punkty (PC)',
  bidSuitRange: 'Kolor odzywki',
  partnerSuitRange: 'Kolor partnera',
  opponentSuitRange: 'Kolor przeciwnika',
  otherSuitsRange: 'Pozostałe kolory',
};

const flagLabels: Record<FlagKey, string> = {
  higherFirst: 'Przy kilku kolorach wyższy',
  oneRoundForcing: 'Forsujące na jedno okrążenie',
  gameForcing: 'Forsujące do końcówki',
  signOff: 'Do gry',
  settlesColor: 'Ustala kolor gry',
};

/**
 * Reguły, z których powstaje drzewo systemu. Generowanie zapisuje system - drzewo ogląda się potem w edytorze.
 */
export function GeneratorPage() {
  const navigate = useNavigate();
  const [searchParams] = useSearchParams();
  const systemId = searchParams.get('system');

  const [system, setSystem] = useState<BiddingSystem | null>(null);
  const [rules, setRules] = useState<SystemRule[]>([]);
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [pending, setPending] = useState<GenerateSystemResponse | null>(null);

  useEffect(() => {
    if (systemId === null) {
      return;
    }

    let cancelled = false;
    getBiddingSystem(systemId).then(
      (loaded) => {
        if (!cancelled) {
          setSystem(loaded);
          setRules(structuredClone(loaded.generator ?? []));
        }
      },
      (reason) => { if (!cancelled) { setError(describe(reason)); } },
    );

    return () => { cancelled = true; };
  }, [systemId]);

  const dirty = useMemo(() => system !== null && JSON.stringify(rules) !== JSON.stringify(system.generator ?? []), [rules, system]);
  const blocker = useBlocker(({ currentLocation, nextLocation }) => dirty && currentLocation.pathname !== nextLocation.pathname);
  const selected = rules.find((rule) => rule.ruleId === selectedId) ?? null;

  const update = (ruleId: string, patch: Partial<SystemRule>) => {
    setRules((current) => current.map((rule) => (rule.ruleId === ruleId ? { ...rule, ...patch } : rule)));
  };

  const add = (section: RuleSection) => {
    const rule = createRule(section, rules);
    setRules((current) => [...current, rule]);
    setSelectedId(rule.ruleId ?? null);
  };

  const persist = async (generated: BiddingSystem) => {
    await saveBiddingSystem(systemId!, generated);
    setSystem(generated);
    setRules(structuredClone(generated.generator ?? []));
    setNotice(`Wygenerowano i zapisano: ${countBids(generated)} odzywek.`);
  };

  const run = async (operation: () => Promise<void>) => {
    setBusy(true);
    setError(null);
    setNotice(null);
    try {
      await operation();
    } catch (reason) {
      setError(describe(reason));
    } finally {
      setBusy(false);
    }
  };

  const generate = () => run(async () => {
    const result = await generateBiddingSystem(system!, rules);
    if (result.conflicts.length === 0) {
      await persist(result.system);
    } else {
      setPending(result);
    }
  });

  const status = (
    <>
      {busy && <span className="status">Pracuję…</span>}
      {notice && <span className="status notice">{notice}</span>}
      {error && <span className="status error">{error}</span>}
      {!busy && notice === null && error === null && system !== null ? <span className="status">{dirty ? 'Reguły zmienione' : `Reguł: ${rules.length}`}</span> : null}
    </>
  );

  return (
    <div className="generator-view">
      <UnsavedChangesPrompt blocker={blocker} />
      <h1 className="sr-only">Generator systemu</h1>

      <ToolBar status={status}>
        <Button icon={BackIcon} className={toolbarKeep} disabled={systemId === null} onClick={() => navigate(`${appRoot}/tools/bidding-browser?system=${systemId}`)}>
          {system?.systemName ?? 'System'}
        </Button>

        <span className="toolbar-separator" />

        <MenuPopup
          label="Dodaj regułę"
          icon={PlusIcon}
          disabled={system === null}
          actions={sections.map(({ section, label }) => ({ label, icon: PlusIcon, onClick: () => add(section) }))}
        />

        <Button variant="primary" icon={SettingsIcon} className={toolbarKeepLonger} disabled={busy || system === null} onClick={generate}>
          Generuj i zapisz
        </Button>
      </ToolBar>

      {systemId === null ? (
        <p className="generator-message">Generator otwiera się z menu systemu w edytorze, dla zapisanego systemu.</p>
      ) : (
        <div className="generator-workspace">
          <section className="generator-pane generator-list" aria-label="Reguły">
            <p className="generator-intro">
              Drzewo powstaje z reguł do drugiego poziomu: otwarcia i wejścia, potem odpowiedzi. Dalej licytacja idzie z
              bilansu. Gdy pasuje kilka reguł, wygrywa niższy priorytet.
            </p>

            {sections.map(({ section, label }) => {
              const listed = rules
                .filter((rule) => rule.section === section)
                .sort((left, right) => (toNumber(left.priority) ?? 0) - (toNumber(right.priority) ?? 0));

              return (
                <div key={section} className="generator-section">
                  <h2>{label}</h2>
                  {listed.length === 0 ? <p className="generator-empty">Brak reguł.</p> : null}
                  {listed.map((rule) => (
                    <MenuRow key={rule.ruleId} selected={rule.ruleId === selectedId} title={summarise(rule)} onClick={() => setSelectedId(rule.ruleId ?? null)}>
                      <span className="generator-priority">{toNumber(rule.priority) ?? 0}</span>
                      {summarise(rule)}
                    </MenuRow>
                  ))}
                </div>
              );
            })}
          </section>

          <aside className="generator-pane generator-editor">
            {selected === null ? (
              <p className="generator-empty">Wybierz regułę z listy albo dodaj nową.</p>
            ) : (
              <>
                <div className="generator-editor-head">
                  <h2>{sections.find((entry) => entry.section === selected.section)?.label}</h2>
                  <Button
                    variant="danger"
                    icon={TrashIcon}
                    onClick={() => {
                      setRules((current) => current.filter((rule) => rule.ruleId !== selected.ruleId));
                      setSelectedId(null);
                    }}
                  >
                    Usuń regułę
                  </Button>
                </div>
                <RuleEditor rule={selected} onChange={(patch) => update(selected.ruleId ?? '', patch)} />
              </>
            )}
          </aside>
        </div>
      )}

      {pending === null ? null : (
        <ConfirmDialog
          title="Nadpisać ręczne zmiany?"
          question="Te odzywki zostały zmienione w drzewie ręcznie, a nowe reguły też je zmieniają. Generowanie zastąpi je wersją z reguł:"
          confirmLabel="Generuj mimo to"
          confirmIcon={SettingsIcon}
          danger
          busy={busy}
          onConfirm={() => {
            const result = pending;
            setPending(null);
            void run(() => persist(result.system));
          }}
          onClose={() => setPending(null)}
        >
          <ul className="generator-conflicts">
            {pending.conflicts.map((conflict) => (
              <li key={conflict.nodeId}>{conflict.path}</li>
            ))}
          </ul>
        </ConfirmDialog>
      )}
    </div>
  );
}


function RuleEditor({ rule, onChange }: { rule: SystemRule; onChange: (patch: Partial<SystemRule>) => void }) {
  const section = rule.section ?? 'Opening';
  const hasOpponent = section === 'Defence' || section === 'InterjectedResponse' || (section === 'Response' && rule.afterDefence === true);
  const hasPartner = section === 'Response' || section === 'InterjectedResponse';

  const ranges: RangeKey[] = ['pointsRange', 'bidSuitRange'];
  if (hasPartner) {
    ranges.push('partnerSuitRange');
  }
  if (hasOpponent) {
    ranges.push('opponentSuitRange');
  }
  ranges.push('otherSuitsRange');

  const setBound = (key: RangeKey, bound: 'lower' | 'upper', raw: string) => {
    const range: NumberRange = { ...(rule[key] ?? {}), [bound]: parseNumber(raw) };
    onChange({ [key]: range.lower == null && range.upper == null ? null : range } as Partial<SystemRule>);
  };

  return (
    <div className="generator-form">
      <RuleBidEditor label="Odzywka" value={rule.bid ?? null} kinds={['Suit', 'NoTrump', 'Raise', 'Double', 'Redouble']} onChange={(bid) => onChange({ bid: bid ?? undefined })} />

      {section === 'Opening' ? null : (
        <RuleBidEditor
          label={section === 'Defence' ? 'Po otwarciu przeciwnika' : 'Po odzywce partnera'}
          value={rule.after ?? null}
          kinds={['Suit', 'NoTrump', 'Double']}
          optional
          onChange={(after) => onChange({ after })}
        />
      )}

      {section !== 'InterjectedResponse' ? null : (
        <RuleBidEditor label="Wtrącenie przeciwnika" value={rule.interjection ?? null} kinds={['Suit', 'NoTrump', 'Double']} optional onChange={(interjection) => onChange({ interjection })} />
      )}

      {!hasPartner ? null : (
        <CheckBox checked={rule.afterDefence === true} onChange={(afterDefence) => onChange({ afterDefence })}>
          Partner wszedł w obronie, a nie otworzył
        </CheckBox>
      )}

      <table className="generator-ranges">
        <thead>
          <tr>
            <th scope="col">Warunek</th>
            <th scope="col">od</th>
            <th scope="col">do</th>
          </tr>
        </thead>
        <tbody>
          {ranges.map((key) => (
            <tr key={key}>
              <th scope="row">{rangeLabels[key]}</th>
              {(['lower', 'upper'] as const).map((bound) => (
                <td key={bound}>
                  <TextBox
                    type="number"
                    min={0}
                    aria-label={`${rangeLabels[key]}, ${bound === 'lower' ? 'od' : 'do'}`}
                    value={String(toNumber(rule[key]?.[bound]) ?? '')}
                    onChange={(raw) => setBound(key, bound, raw)}
                  />
                </td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>

      <div className="generator-fields">
        <Field label="Priorytet" hint="0 przed wszystkim, wyższa liczba później.">
          <TextBox type="number" min={0} value={String(toNumber(rule.priority) ?? 0)} onChange={(raw) => onChange({ priority: parseNumber(raw) ?? 0 })} />
        </Field>

        {!hasOpponent ? null : (
          <Field label="Zatrzymania przeciwnika" hint="Zatrzymania w kolorze przeciwnika. As (1), drugi król (1), trzecia dama (1); zero oznacza brak zatrzymania.">
            <TextBox type="number" min={0} step={0.5} value={String(toNumber(rule.opponentStops) ?? '')} onChange={(raw) => onChange({ opponentStops: parseNumber(raw) })} />
          </Field>
        )}
      </div>

      <div className="generator-flags">
        {(Object.keys(flagLabels) as FlagKey[]).map((key) => (
          <CheckBox key={key} checked={rule[key] === true} onChange={(checked) => onChange({ [key]: checked } as Partial<SystemRule>)}>
            {flagLabels[key]}
          </CheckBox>
        ))}
      </div>

      <Field label="Znaczenie" hint="Puste - składane z warunków. {kolor} zastępuje nazwę koloru odzywki.">
        <TextBox value={rule.condition ?? ''} placeholder="Automatyczne" onChange={(condition) => onChange({ condition: condition === '' ? null : condition })} />
      </Field>
    </div>
  );
}


function RuleBidEditor({ label, value, kinds, optional = false, onChange }: {
  label: string;
  value: RuleBid | null;
  kinds: RuleBidKind[];
  optional?: boolean;
  onChange: (value: RuleBid | null) => void;
}) {
  const kindOptions = [
    ...(optional ? [{ value: 'Any', label: 'Dowolna' }] : []),
    ...kinds.map((kind) => ({ value: kind as string, label: kindLabels[kind] })),
  ];

  const kind = value?.kind ?? null;
  const levelHint = kind === 'Raise' ? 'Puste - końcówka w kolorze partnera.' : 'Puste - najniższy możliwy poziom (albo o jeden wyżej ze skokiem).';

  return (
    <fieldset className="generator-bid">
      <legend>{label}</legend>

      <Field label="Rodzaj">
        <ComboBox
          value={kind ?? 'Any'}
          options={kindOptions}
          onChange={(next) => onChange(next === 'Any' ? null : { kind: next as RuleBidKind, suits: value?.suits ?? 'Any', level: value?.level ?? null, jump: value?.jump ?? false })}
        />
      </Field>

      {kind !== 'Suit' ? null : (
        <Field label="Kolory" hint="Kolor partnera i przeciwnika nie jest nowym kolorem, więc nie wchodzi w grę.">
          <ComboBox
            value={value?.suits ?? 'Any'}
            options={(Object.keys(suitLabels) as SuitSet[]).map((suit) => ({ value: suit, label: suitLabels[suit] }))}
            onChange={(suits) => onChange({ ...value, suits })}
          />
        </Field>
      )}

      {kind === 'Suit' || kind === 'NoTrump' || kind === 'Raise' ? (
        <Field label="Poziom" hint={levelHint}>
          <TextBox type="number" min={1} max={7} value={String(toNumber(value?.level) ?? '')} onChange={(raw) => onChange({ ...value, level: parseNumber(raw) })} />
        </Field>
      ) : null}

      {kind !== 'Suit' ? null : (
        <CheckBox checked={value?.jump === true} onChange={(jump) => onChange({ ...value, jump })}>Ze skokiem</CheckBox>
      )}
    </fieldset>
  );
}


function createRule(section: RuleSection, rules: SystemRule[]): SystemRule {
  const priority = Math.max(-1, ...rules.filter((rule) => rule.section === section).map((rule) => toNumber(rule.priority) ?? 0)) + 1;
  const anySuitAtOne: RuleBid = { kind: 'Suit', suits: 'Any', level: 1, jump: false };

  return {
    ruleId: newNodeId(),
    section,
    priority,
    after: section === 'Opening' ? null : anySuitAtOne,
    interjection: section === 'InterjectedResponse' ? { kind: 'Suit', suits: 'Any', level: null, jump: false } : null,
    bid: section === 'InterjectedResponse' ? { kind: 'Double', suits: 'Any', level: null, jump: false } : { kind: 'Suit', suits: 'Any', level: section === 'Response' ? null : 1, jump: false },
  };
}


function summarise(rule: SystemRule): string {
  const parts = [describeBid(rule.bid)];
  if (rule.section !== 'Opening') {
    parts.push(`po: ${rule.after == null ? 'dowolnej' : describeBid(rule.after)}${rule.afterDefence ? ' (wejście)' : ''}`);
  }
  if (rule.section === 'InterjectedResponse') {
    parts.push(`wtrącenie: ${rule.interjection == null ? 'dowolne' : describeBid(rule.interjection)}`);
  }
  if (rule.pointsRange != null) {
    parts.push(`${toNumber(rule.pointsRange.lower) ?? 0}${rule.pointsRange.upper == null ? '+' : `-${toNumber(rule.pointsRange.upper)}`} PC`);
  }

  return parts.join(' · ');
}


function describeBid(bid: RuleBid | null | undefined): string {
  const level = toNumber(bid?.level);
  switch (bid?.kind) {
    case 'NoTrump':
      return level === null ? 'BA' : `${level} BA`;
    case 'Raise':
      return level === null ? 'podniesienie do końcówki' : `podniesienie na ${level}`;
    case 'Double':
      return 'kontra';
    case 'Redouble':
      return 'rekontra';
    case 'Suit': {
      const suits = bid.suits ?? 'Any';
      const name = suits === 'Any' || suits === 'Majors' || suits === 'Minors' ? `${suitLabels[suits].toLowerCase()} kolor` : suitLabels[suits].toLowerCase();
      return `${name}${level === null ? '' : ` na ${level}`}${bid.jump ? ' ze skokiem' : ''}`;
    }
    default:
      return 'dowolna';
  }
}


function countBids(system: BiddingSystem): number {
  const count = (nodes: BidNode[] | null | undefined): number => (nodes ?? []).reduce((sum, node) => sum + 1 + count(node.nextBids), 0);
  return (system.roots ?? []).reduce((sum, root) => sum + count(root.bids), 0);
}


function parseNumber(raw: string): number | null {
  return raw.trim() === '' ? null : Number(raw);
}


function describe(reason: unknown): string {
  return reason instanceof Error ? reason.message : String(reason);
}
