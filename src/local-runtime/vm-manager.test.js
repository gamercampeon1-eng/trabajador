import test from "node:test";
import assert from "node:assert/strict";
import os from "node:os";
import path from "node:path";
import { VmManager } from "./vm-manager.js";

test("reports missing QEMU honestly without spawning processes", async () => {
  const rootDir = path.join(os.tmpdir(), "trabajodor-no-qemu-" + process.pid);
  const vm = new VmManager({
    rootDir,
    dataDir: path.join(rootDir, "data", "linux-vm"),
    env: { PATH: "", TRABAJODOR_QEMU_BIN: path.join(rootDir, "missing-qemu") },
  });
  const status = await vm.status();
  assert.equal(status.qemuAvailable, false);
  assert.equal(status.qemuImgAvailable, false);
  assert.equal(status.running, false);
  assert.match(status.reason, /QEMU/);
  assert.equal(vm.getVncPort(), null);
});
