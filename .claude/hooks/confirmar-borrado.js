#!/usr/bin/env node
/**
 * PreToolUse (Bash | PowerShell) — REGLA BASE GLOBAL DE FABIA:
 * nunca se borra nada sin permiso explícito de Fabia.
 *
 * Las reglas `ask` de settings.json cubren los comandos directos
 * (rm, del, Remove-Item…). Este hook cubre los envoltorios: `powershell -c`,
 * `node -e`, `python -c`, npm scripts, etc., donde el borrado viaja adentro
 * del string y ninguna regla de permisos lo ve.
 *
 * No bloquea: fuerza el prompt de confirmación (permissionDecision "ask").
 */
const PATRONES = [
  [/\brm\b|\brmdir\b|\bunlink\b/i, "rm / rmdir / unlink"],
  [/\bdel\b|\berase\b/i, "del / erase"],
  [/Remove-Item|Remove-ItemProperty|Clear-Content/i, "Remove-Item / Clear-Content"],
  [/\bgit\s+rm\b/i, "git rm"],
  [/\bgit\s+clean\b/i, "git clean"],
  [/\bgit\s+reset\s+--hard\b/i, "git reset --hard"],
  [/\brimraf\b/i, "rimraf"],
  [/shutil\.rmtree|os\.remove|os\.unlink|\.unlink\(/i, "borrado desde Python"],
  [/fs\.rm\b|fs\.rmSync|fs\.unlink|fs\.rmdir|rmSync\(/i, "borrado desde Node"],
  [/-Recurse\s+-Force|-Force\s+-Recurse/i, "-Recurse -Force"],
  [/\bdrop\s+(table|database|schema|column)\b/i, "DROP en SQL"],
  [/\bdelete\s+from\b|\btruncate\s+table\b/i, "DELETE / TRUNCATE en SQL"],
  [/\bfind\b[\s\S]*-delete\b/i, "find -delete"],
];

let raw = "";
process.stdin.on("data", (c) => (raw += c));
process.stdin.on("end", () => {
  let cmd = "";
  try {
    const input = JSON.parse(raw || "{}");
    cmd = String(input?.tool_input?.command ?? "");
  } catch {
    process.exit(0); // payload ilegible: no interferir
  }
  if (!cmd) process.exit(0);

  const hit = PATRONES.find(([re]) => re.test(cmd));
  if (!hit) process.exit(0);

  process.stdout.write(
    JSON.stringify({
      hookSpecificOutput: {
        hookEventName: "PreToolUse",
        permissionDecision: "ask",
        permissionDecisionReason:
          `Este comando puede borrar datos (${hit[1]}). Regla base global: ` +
          `no se borra NADA sin permiso explícito de Fabia. Revisá qué toca antes de aprobar.`,
      },
    })
  );
  process.exit(0);
});
