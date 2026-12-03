# toolkit

A collection of useful scripts, programs, templates and utilities for my workflows

## Codex plugins

The **Toolkit** marketplace includes an editable [engineering skills bundle](plugins/engineering-skills/skills) for planning, TDD, code review and other development workflows. Each skill has its own `SKILL.md` and any supporting files. The bundle is adapted from the [upstream engineering skills at `58af1d7`](https://github.com/mattpocock/skills/tree/58af1d77d729302e277e034758973e42561a63f8/skills/engineering) and preserves the [MIT license](plugins/engineering-skills/LICENSE).

To use the marketplace from GitHub, run:

```sh
codex plugin marketplace add ht7770/toolkit --ref main
codex plugin add engineering-skills@toolkit
```

Run `codex plugin marketplace upgrade toolkit` to fetch catalog updates.
