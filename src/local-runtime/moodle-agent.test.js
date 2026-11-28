import test from "node:test";
import assert from "node:assert/strict";
import { isPrivateAddress, stripHtml, generateAssignmentDraft } from "./moodle-agent.js";

test("stripHtml converts assignment markup into safe readable text", () => {
  assert.equal(stripHtml("<p>Hola&nbsp;mundo</p><p>2 &lt; 3 &amp; 4 &gt; 1</p>"), "Hola mundo\n2 < 3 & 4 > 1");
});

test("private, loopback and link-local addresses are rejected", () => {
  for (const address of ["127.0.0.1", "10.0.0.2", "172.20.1.1", "192.168.1.2", "169.254.1.2", "::1", "fd00::1"]) {
    assert.equal(isPrivateAddress(address), true, address);
  }
  for (const address of ["8.8.8.8", "1.1.1.1", "2606:4700:4700::1111"]) {
    assert.equal(isPrivateAddress(address), false, address);
  }
});

test("agent rejects empty assignments before contacting the local model", async () => {
  await assert.rejects(generateAssignmentDraft({ task: " " }), /Pega el enunciado/);
});

test("agent rejects oversized task descriptions before contacting the local model", async () => {
  await assert.rejects(generateAssignmentDraft({ task: "a".repeat(24001) }), /24.000 caracteres/);
});

test("agent rejects input containing only whitespace", async () => {
  await assert.rejects(generateAssignmentDraft({ task: "   \n  " }), /Pega el enunciado/);
});
