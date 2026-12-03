# toolkit

A collection of useful scripts, programs, templates and utilities for my workflows

## Codex plugins

The **Toolkit** marketplace includes [Matt Pocock’s skills](https://github.com/mattpocock/skills) for planning, TDD, code review and other engineering workflows. The [marketplace catalog](.agents/plugins/marketplace.json) pins the upstream Git revision.

To use the marketplace from GitHub, run:

```sh
codex plugin marketplace add ht7770/toolkit --ref main
codex plugin add mattpocock-skills@toolkit
```

Run `codex plugin marketplace upgrade toolkit` to fetch catalog updates.
