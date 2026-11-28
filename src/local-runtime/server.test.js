import test from "node:test";
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../..");
const origin = "http://127.0.0.1:4179";

test("local server serves app and noVNC, and rejects unauthorised actions", async () => {
  const child = spawn(process.execPath, ["src/local-runtime/server.js"], {
    cwd: root,
    env: { ...process.env, TRABAJODOR_VM_ACCEL: "tcg" },
    stdio: "ignore",
    windowsHide: true,
  });
  let cookie = "";
  try {
    let ready = false;
    for (let attempt = 0; attempt < 40; attempt += 1) {
      try {
        const response = await fetch(origin + "/api/health");
        if (response.ok) { ready = true; break; }
      } catch { /* el servidor aún está arrancando */ }
      await new Promise((resolve) => setTimeout(resolve, 150));
    }
    assert.equal(ready, true, "el servidor local debe arrancar");
    const home = await fetch(origin + "/");
    assert.equal(home.status, 200);
    assert.match(home.headers.get("content-security-policy") || "", /frame-ancestors 'none'/);
    cookie = (home.headers.get("set-cookie") || "").split(";")[0];
    assert.match(cookie, /^trabajodor_local=/);

    const privateReadDenied = await fetch(origin + "/api/moodle/status");
    assert.equal(privateReadDenied.status, 403);
    const privateReadAllowed = await fetch(origin + "/api/moodle/status", { headers: { Cookie: cookie } });
    assert.equal(privateReadAllowed.status, 200);

    const novnc = await fetch(origin + "/vendor/novnc/core/rfb.js");
    assert.equal(novnc.status, 200);
    assert.match(novnc.headers.get("content-type") || "", /javascript/);
    const docs = await fetch(origin + "/docs/LOCAL_LINUX_VM.md");
    assert.equal(docs.status, 200);

    const denied = await fetch(origin + "/api/moodle/disconnect", {
      method: "POST",
      headers: { "Content-Type": "application/json", Origin: origin },
      body: "{}",
    });
    assert.equal(denied.status, 403);

    const badOrigin = await fetch(origin + "/api/moodle/disconnect", {
      method: "POST",
      headers: { "Content-Type": "application/json", Origin: "https://evil.example", Cookie: cookie },
      body: "{}",
    });
    assert.equal(badOrigin.status, 403);

    const accepted = await fetch(origin + "/api/moodle/disconnect", {
      method: "POST",
      headers: { "Content-Type": "application/json", Origin: origin, Cookie: cookie },
      body: "{}",
    });
    assert.equal(accepted.status, 200);

    const draftSave = await fetch(origin + "/api/agent/drafts", {
      method: "POST",
      headers: { "Content-Type": "application/json", Origin: origin, Cookie: cookie },
      body: JSON.stringify({ name: "draft-123.md", content: "# Mi actividad\\n\\nBorrador de prueba válido." }),
    });
    assert.equal(draftSave.status, 200);
    const privateDraftPath = await fetch(origin + "/data/moodle-drafts/draft-123.md");
    assert.equal(privateDraftPath.status, 404);
    const privateVmState = await fetch(origin + "/data/linux-vm/state.json");
    assert.equal(privateVmState.status, 404);
    const privatePackage = await fetch(origin + "/package.json");
    assert.equal(privatePackage.status, 404);
    const draftRead = await fetch(origin + "/api/agent/drafts/draft-123.md", { headers: { Cookie: cookie } });
    assert.equal(draftRead.status, 200);
    assert.match((await draftRead.json()).content, /Borrador de prueba/);
    const badDraftName = await fetch(origin + "/api/agent/drafts", {
      method: "POST",
      headers: { "Content-Type": "application/json", Origin: origin, Cookie: cookie },
      body: JSON.stringify({ name: "../secreto.md", content: "Esto no debe guardarse." }),
    });
    assert.equal(badDraftName.status, 400);
    const drafts = await fetch(origin + "/api/agent/drafts", { headers: { Cookie: cookie } });
    assert.deepEqual((await drafts.json()).drafts.map((item) => item.name), ["draft-123.md"]);
  } finally {
    child.kill("SIGTERM");
    await new Promise((resolve) => {
      if (child.exitCode !== null) return resolve();
      child.once("exit", resolve);
      setTimeout(resolve, 3000).unref();
    });
  }
});
