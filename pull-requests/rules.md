The shop has no network rules today. Any pod on the cluster can reach its database.

This pull request closes the project and opens only what the shop needs.

**Who may talk to whom after the merge**

| From | To | Port | Why |
|---|---|---|---|
| the router | web | 8080 | the public page |
| web | api | 8080 | the web page asks the api |
| api | database | 5432 | the api asks the database |
| every pod in the project | cluster DNS | 5353 | name lookups |

Everything else is closed, in both directions. A pod in another project no longer reaches web, api or database.

**Where the rules come from**

A coding agent drafted them from the shop's own manifests in `apps/shop/base`. The environment variables `API_URL` and `DB_URL` name the only two connections the shop needs, and the route makes the web page public.

**How to check after the merge**

- The shop's page still shows both of its connections as ok.
- The visitor's page shows all three of its attempts as blocked.

Drafted by a coding agent. A person merges.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
