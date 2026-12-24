# Caudals agent skills

Teaches your coding agent to work with [Caudals](https://caudals.com), which asks AI agents test questions, checks every answer against their rules with evidence and monitors them in production.

```bash
npx skills add caudals/skills -y
```

Works with Claude Code, Cursor, Codex, GitHub Copilot, Windsurf, Gemini CLI and the other agents the [skills CLI](https://github.com/vercel-labs/skills) supports. The repository is also a Cursor plugin.

## What is inside

- [`caudals-evals`](skills/caudals-evals/SKILL.md): write the first test questions for the agent in your repository, trace it, run evaluations from code and CI, gate a release on a pass rate, read results, and receive signed webhooks. It reads [docs.caudals.com](https://docs.caudals.com) for the details and includes a small `curl` and `jq` helper.
- [`caudals-api`](rules/caudals-api.mdc): a Cursor rule that keeps keys, idempotency keys, release gates and webhook checks safe.

Try asking your agent:

- "Write 12 test questions for our support agent."
- "Trace our support agent to Caudals."
- "Fail the release when the Caudals pass rate is under 85 %."
- "Which questions failed in our last evaluation?"

## Setup

1. [Request access](https://app.caudals.com/request-access). The [demo](https://caudals.com/en/demo) needs no account.
2. Run `npx caudals login` and approve it in the browser. The key is saved on your computer and never goes through the chat.
3. For CI, create a key in **Settings**, **API keys** with the scopes you need and keep it as the secret `CAUDALS_API_KEY`. Never commit it.

## What an evaluation is not

An evaluation is evidence. It does not certify an agent or make anyone compliant with the EU AI Act. Caudals' certification is a separate process, [CTS-1](https://caudals.com/en/certification), its own private standard. It is not accredited, it is not a conformity assessment and it guarantees nothing. Adversarial tests only run with the agent owner's written authorisation.

Questions: hello@caudals.com. Licence: [MIT](LICENSE).
