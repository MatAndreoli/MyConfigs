<!-- Your instructions for every coding agent. Omarchy links this file into each agent harness (Claude Code, Codex, Pi, OpenCode, and the rest), so what you write here applies to all of them. -->

## Modelos (Claude Code)

Em todo subagente, passe `model` explicitamente, mesmo quando um skill pedir outro modelo:
- `haiku`: buscas, exploração e tarefas mecânicas simples. Nunca revisões.
- `opus`: só planejamento e a revisão final do branch.
- `sonnet`: todo o resto, incluindo implementação, correções e revisões pequenas.

Nunca use Fable.

## Respostas

Responda sempre de forma concisa.
