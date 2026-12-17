"""Extra request names for a model (the config file's per-entry "aliases" list).

Basalt's own config has one alias per model ("alias"), the name /v1/models lists. This module adds a list of further
names a request may use for the same model, without changing the file, the engine or the listed id. server.py calls
extra_aliases() on each config entry and sets Service.extra_names; service.Service.served_names() appends them.

It works by reading the raw JSON config again (the server's parser drops unknown keys), so an entry keeps its "alias"
and gains "aliases": ["deepseek-v4.1-flash", ...]. A name that looks like an option is refused by the server's own
config check; a name equal to another model's alias is refused here, so a start never routes a name ambiguously.
"""
from __future__ import annotations

import json
import os
from pathlib import Path


def _raw_config(path: str) -> dict:
    with open(path, encoding="utf-8") as f:
        raw = json.load(f)
    return raw if isinstance(raw, dict) else {}


def config_extras(config_path: str | None, model_path: str, alias: str | None) -> list[str]:
    """The "aliases" list of the config entry that runs `model_path` (matched by its absolute path, else by basename),
    or [] when there is no config, no such entry, or no list."""
    if not config_path:
        return []
    try:
        raw = _raw_config(config_path)
    except (OSError, json.JSONDecodeError):
        return []
    entries = raw.get("models")
    if not isinstance(entries, list):
        return []
    here = Path(os.path.abspath(config_path)).parent
    want = os.path.normcase(os.path.abspath(model_path))
    for entry in entries:
        if not isinstance(entry, dict):
            continue
        model = entry.get("model")
        if not isinstance(model, str) or not model.strip():
            continue
        full = os.path.normcase(os.path.abspath(str(here / os.path.expanduser(model))))
        if full != want:
            continue
        names = entry.get("aliases")
        if not isinstance(names, list):
            return []
        out: list[str] = []
        for name in names:
            if isinstance(name, str) and name.strip() and name.strip() not in out:
                if alias and name.strip() == alias:
                    continue          # already the listed id
                out.append(name.strip())
        return out
    return []


def check_unique(extras_by_model: list[tuple[str, list[str]]]) -> str | None:
    """A name that two models answer to, or that is one model's listed alias while another also lists it: the
    message for the start to refuse, else None. `extras_by_model`: [(listed alias, extra names)]."""
    seen: dict[str, str] = {}
    for alias, extras in extras_by_model:
        if alias:
            seen[alias] = alias
    for alias, extras in extras_by_model:
        for name in extras:
            owner = seen.get(name)
            if owner is not None and owner != alias:
                return f"--config: {name!r} is a name of two models ({owner!r} and {alias or 'an unnamed model'}): " \
                       f"give each its own names"
            seen[name] = alias or name
    return None
