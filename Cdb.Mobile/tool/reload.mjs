// Hot reload działającego `flutter run` z zewnątrz - to samo co `r` w jego terminalu. `node tool/reload.mjs restart` to `R`.
import { execFileSync } from 'node:child_process';

const method = process.argv[2] === 'restart' ? 'hotRestart' : 'reloadSources';

function fail(message) {
  console.error(message);
  process.exit(1);
}

const query =
  "Get-CimInstance Win32_Process -Filter \"CommandLine like '%development-service%cdb_client%' and Name like 'dart%'\" | " +
  'Sort-Object CreationDate | ForEach-Object CommandLine';
const processes = execFileSync('powershell', ['-NoProfile', '-Command', query], { encoding: 'utf8' });
const vmService = [...processes.matchAll(/--vm-service-uri=(\S+)/g)].at(-1)?.[1];
if (!vmService) {
  fail('Nie ma działającego `flutter run` tej aplikacji.');
}

// Maszyna wirtualna przyjmuje jednego klienta, więc odsyła każdego następnego do pośrednika, u którego są usługi Fluttera.
const redirect = await fetch(vmService, { redirect: 'manual' });
const target = new URL(redirect.headers.get('location') ?? vmService);
const base = target.searchParams.get('uri') ?? `ws://${target.host}${target.pathname.replace(/\/?$/, '/')}ws`;
const socket = new WebSocket(base);
setTimeout(() => fail('Flutter nie odpowiedział w 30 s.'), 30_000);

let id = 0;
const pending = new Map();
const call = (name, params = {}) =>
  new Promise((resolve, reject) => {
    pending.set(String(++id), { resolve, reject });
    socket.send(JSON.stringify({ jsonrpc: '2.0', id: String(id), method: name, params }));
  });
const service = new Promise((resolve) => {
  socket.onmessage = ({ data }) => {
    const message = JSON.parse(data);
    const event = message.params?.event;
    if (event?.kind === 'ServiceRegistered' && event.service === method) {
      resolve(event.method);
    }
    const waiting = pending.get(message.id);
    if (waiting) {
      pending.delete(message.id);
      message.error ? waiting.reject(message.error) : waiting.resolve(message.result);
    }
  };
});
socket.onerror = () => fail(`Nie udało się połączyć z ${base}`);

socket.onopen = async () => {
  try {
    const { isolates } = await call('getVM');
    await call('streamListen', { streamId: 'Service' });
    const started = Date.now();
    await call(await service, method === 'reloadSources' ? { isolateId: isolates[0].id } : {});
    console.log(`${method === 'hotRestart' ? 'Hot restart' : 'Hot reload'}: ${Date.now() - started} ms`);
    process.exit(0);
  } catch (error) {
    fail(`Nie przeładowano, błędy pokaże \`flutter analyze\`. ${error.message ?? ""}`);
  }
};
