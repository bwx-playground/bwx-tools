# 1. AI configuration layout

**Date:** 2027-01-02
**Status:** accepted

## Context

The AI configuration comes from my `agent-ready-template`, which is made for infrastructure projects. This repository holds
small tools and is public, so it needs only a part of it.

## Decisions

1. **`AGENTS.md` is the only instruction file with content.** Most tools read it. `CLAUDE.md` imports it.
2. **Skills live in `.agents/skills/`**, and `.claude/skills/` holds symlinks for Claude Code.
3. **The guard stays, although there is no cluster here.** An agent in this folder can still reach `kubectl`, `tofu` or
   cloud tools on the same computer.
4. **The infrastructure skills and Kubernetes files are left out.** One skill for reviewing a tool replaces them.
5. **A test looks for private data.** It finds only known patterns, so a person still reads every change.

## Revisit when

- A tool needs a cluster or a cloud account to be tested.
