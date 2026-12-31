# Privacy

flow-state collects no personal data. It has no server, no analytics and no account.

The plugin is a set of instructions and scripts that run in your own Claude Code session:

- **GitHub** receives what the skills read and write through your `gh` sign-in. [GitHub's privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement) applies.
- **Anthropic** processes your Claude Code session, as it does without this plugin. [Anthropic's privacy policy](https://www.anthropic.com/legal/privacy) applies.
- **Your package hosts** receive requests when a skill runs an install command or a dependency audit. An audit can send your dependency names and versions.

[Data and permissions](plugins/flow-state/README.md#data-and-permissions) describes what the plugin runs, sends and changes.

Questions: [open an issue](https://github.com/kianacox/flow-state/issues). Do not put private data in it.
