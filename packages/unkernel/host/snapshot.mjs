// Boots the image as the page does, waits until the guest takes sessions,
// and saves the machine, so that the page resumes it instead of booting.
// The machine keeps a login shell, detached, which the page's first shell
// tab takes over with its prompt already drawn.
//
// usage: node snapshot.mjs SDK_DIR IMAGE OUT OPTIONS_JSON
import { writeFileSync } from "node:fs";

const [sdk, image, out, json] = process.argv.slice(2);
const { user, cmdline, cpus, memoryMiB, shm, prepare } = JSON.parse(json);
const { createKernel, encodeSnapshot } = await import(`${sdk}/node.mjs`);

// The shell has drawn its prompt once it prints nothing for this long.
const QUIET_MS = 3000;

const vm = await createKernel({
  distro: image,
  cmdline,
  memoryMiB,
  cpus,
  shm,
  worker: true,
  // The guest configures its network over DHCP from the stack itself; the
  // build has no network to reach.
  net: { kind: "net", backend: { kind: "direct" } },
  onOutput: (bytes) => process.stderr.write(bytes),
});

async function run(file, args, as) {
  const result = await vm.exec(file, args, { user: as, timeout: 600000 });
  if (result.exitCode !== 0)
    throw new Error(`${file} exited ${result.exitCode}: ${result.stderr}`);
}

await run("/run/current-system/sw/bin/true", [], user);
if (prepare) await run(prepare, [], "root");

// The page's shell session (main.js openSession).
const shell = await vm.spawn(
  "/run/current-system/sw/bin/bash",
  ["-lc", 'exec "$SHELL" -l'],
  { user, detachable: true },
);
if (!shell.sessionId) throw new Error("the guest's kwtty cannot detach");
const reader = shell.output.getReader();
let quiet;
await new Promise((settled, failed) => {
  // Read until the stream ends, so the guest never waits for credit.
  const pump = async () => {
    for (;;) {
      const { done } = await reader.read();
      if (done) return failed(new Error("the shell ended before the snapshot"));
      clearTimeout(quiet);
      quiet = setTimeout(settled, QUIET_MS);
    }
  };
  pump().catch(failed);
});

const snapshot = await vm.snapshot({ stop: true });
writeFileSync(out, encodeSnapshot(snapshot));
process.exit(0);
