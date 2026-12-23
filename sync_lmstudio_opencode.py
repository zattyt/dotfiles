#!/usr/bin/env python3
"""Refresh OpenCode's LM Studio models. Python 3.9+; no dependencies.

Start LM Studio's local server, then run:
  python3 sync_lmstudio_opencode.py --dry-run
  python3 sync_lmstudio_opencode.py

Defaults to ~/.config/opencode/opencode.json and its lmstudio provider.
Lists downloaded LLMs (including unloaded models); excludes embeddings.
Requires LM Studio's native REST API (v1, or legacy v0).
Existing model settings survive when their API IDs still match. Removed models
are pruned. A removed LM Studio default is cleared so you can choose another.
JSON configs only: JSONC is rejected without modifying the file.
Backups are created beside the config before each change. Symlinks are followed.

Optional:
  --loaded-only             Include only models already loaded in memory
  --set-default MODEL_ID    Choose one of the discovered models as the default
  --url http://localhost:1234  Override the server address
  --config PATH            Use another config file
  --provider PROVIDER_ID   Use another provider key
  LM_API_TOKEN=...         Authentication token, if LM Studio requires one

After syncing, restart OpenCode and open /models. Enable LM Studio's
Just-In-Time loading if you want to select downloaded, unloaded models.
"""

import argparse
import copy
import datetime
import json
import os
from pathlib import Path
import stat
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request


class SyncError(Exception):
    pass


def require_object(value, label):
    if not isinstance(value, dict):
        raise SyncError(f"{label} must be a JSON object.")
    return value


def server_root(url):
    parsed = urllib.parse.urlsplit(url)
    if parsed.scheme not in ("http", "https") or not parsed.hostname:
        raise SyncError("Server URL must be an http:// or https:// address.")
    if parsed.username or parsed.password or parsed.query or parsed.fragment:
        raise SyncError("Server URL cannot contain credentials, query parameters, or fragments.")
    path = parsed.path.rstrip("/")
    for suffix in ("/api/v1", "/api/v0", "/v1"):
        if path.endswith(suffix):
            path = path[:-len(suffix)]
            break
    return urllib.parse.urlunsplit((parsed.scheme, parsed.netloc, path, "", ""))


def fetch_models(root, token, loaded_only=False):
    headers = {"Accept": "application/json"}
    if token:
        headers["Authorization"] = "Bearer " + token
    for version in ("v1", "v0"):
        request = urllib.request.Request(root + f"/api/{version}/models", headers=headers)
        try:
            with urllib.request.urlopen(request, timeout=10) as response:
                payload = json.load(response)
        except urllib.error.HTTPError as exc:
            if exc.code in (404, 405):
                continue
            if exc.code in (401, 403):
                raise SyncError("LM Studio rejected authentication. Set LM_API_TOKEN.") from exc
            raise SyncError(f"LM Studio returned HTTP {exc.code}.") from exc
        except (urllib.error.URLError, TimeoutError, OSError) as exc:
            raise SyncError("Cannot reach LM Studio. Start its local server and check --url.") from exc
        except (ValueError, UnicodeError) as exc:
            raise SyncError("LM Studio returned invalid JSON; config was not changed.") from exc

        require_object(payload, "LM Studio response")
        rows = payload.get("models" if version == "v1" else "data")
        if not isinstance(rows, list):
            raise SyncError("LM Studio response is missing its model list.")
        models = {}
        for row in rows:
            require_object(row, "Model record")
            kind = row.get("type")
            if kind in ("embedding", "embeddings"):
                continue
            if kind not in ("llm", "vlm"):
                raise SyncError(f"Unrecognized model type: {kind!r}; config was not changed.")
            model_id = row.get("key" if version == "v1" else "id")
            if not isinstance(model_id, str) or not model_id.strip():
                raise SyncError("LM Studio returned a model without an identifier.")
            name = row.get("display_name") or model_id
            if not isinstance(name, str):
                raise SyncError("LM Studio returned an invalid model name.")
            if version == "v1":
                instances = row.get("loaded_instances", [])
                if not isinstance(instances, list):
                    raise SyncError("LM Studio returned an invalid loaded_instances list.")
                # Loaded instances can have custom API identifiers; use those.
                ids = []
                for instance in instances:
                    require_object(instance, "Loaded instance")
                    instance_id = instance.get("id")
                    if not isinstance(instance_id, str) or not instance_id.strip():
                        raise SyncError("LM Studio returned a loaded instance without an identifier.")
                    ids.append(instance_id)
                if not ids and not loaded_only:
                    ids = [model_id]
            else:
                ids = [model_id] if not loaded_only or row.get("state") == "loaded" else []
            for identifier in ids:
                if identifier in models:
                    raise SyncError(f"LM Studio returned duplicate identifier {identifier!r}.")
                models[identifier] = {"name": name}
        if not models:
            raise SyncError("No matching LLMs found; config was not changed.")
        return models, version
    raise SyncError("Native model-list API unavailable. Update LM Studio or check --url.")


def refresh(config, provider_id, discovered, root, set_default=None):
    updated = copy.deepcopy(config)
    providers = require_object(updated.setdefault("provider", {}), "provider")
    provider = require_object(providers.setdefault(provider_id, {}), f"provider.{provider_id}")
    old = require_object(provider.get("models", {}), "Provider models")
    models = {}
    for identifier in sorted(discovered):
        entry = copy.deepcopy(require_object(old.get(identifier, {}), f"Model {identifier}"))
        entry.setdefault("name", discovered[identifier]["name"])
        models[identifier] = entry
    provider["models"] = models
    provider.setdefault("npm", "@ai-sdk/openai-compatible")
    provider.setdefault("name", "LM Studio (local)")
    options = require_object(provider.setdefault("options", {}), "Provider options")
    options["baseURL"] = root + "/v1"
    updated.setdefault("$schema", "https://opencode.ai/config.json")
    cleared = []
    prefix = provider_id + "/"
    for key in ("model", "small_model"):
        value = updated.get(key)
        if isinstance(value, str) and value.startswith(prefix) and value[len(prefix):] not in models:
            del updated[key]
            cleared.append(key)
    if set_default:
        if set_default not in models:
            raise SyncError(f"Default model {set_default!r} is not in the discovered list.")
        updated["model"] = prefix + set_default
    return updated, sorted(set(models) - set(old)), sorted(set(old) - set(models)), cleared


def write_config(path, original, updated):
    path.parent.mkdir(parents=True, exist_ok=True)
    backup = None
    if original is not None:
        stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%S%fZ")
        backup = path.with_name(path.name + ".bak-" + stamp)
        with backup.open("xb") as handle:
            os.chmod(backup, 0o600)
            handle.write(original)
    descriptor, temporary = tempfile.mkstemp(prefix=path.name + ".", dir=path.parent)
    try:
        with os.fdopen(descriptor, "w", encoding="utf-8") as handle:
            handle.write(json.dumps(updated, indent=2, ensure_ascii=False) + "\n")
            handle.flush()
            os.fsync(handle.fileno())
        if original is not None:
            os.chmod(temporary, stat.S_IMODE(path.stat().st_mode))
        current = path.read_bytes() if path.exists() else None
        if current != original:
            raise SyncError("Config changed during sync; rerun the script. Original was not overwritten.")
        os.replace(temporary, path)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)
    return backup


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    config_dir = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "opencode"
    default_config = os.environ.get("OPENCODE_CONFIG") or str(config_dir / "opencode.json")
    parser.add_argument("--config", default=default_config)
    parser.add_argument("--provider", default="lmstudio")
    parser.add_argument("--url", help="Server address; otherwise use provider.options.baseURL")
    parser.add_argument("--loaded-only", action="store_true")
    parser.add_argument("--set-default", metavar="MODEL_ID")
    parser.add_argument("--dry-run", action="store_true", help="Preview changes without writing")
    args = parser.parse_args(argv)
    try:
        path = Path(args.config).expanduser().resolve()
        if not path.exists() and path.suffix == ".json" and path.with_suffix(".jsonc").exists():
            raise SyncError("A JSONC config exists. This script supports JSON only; it will not create a competing config.")
        original = path.read_bytes() if path.exists() else None
        try:
            config = require_object(json.loads(original.decode("utf-8-sig")) if original is not None else {}, "Config")
        except (ValueError, UnicodeError) as exc:
            raise SyncError("Config must be valid JSON (no comments or trailing commas); file was not changed.") from exc
        providers = require_object(config.get("provider", {}), "provider")
        provider = require_object(providers.get(args.provider, {}), "LM Studio provider")
        options = require_object(provider.get("options", {}), "Provider options")
        url = args.url or options.get("baseURL") or "http://localhost:1234"
        if not isinstance(url, str):
            raise SyncError("Provider baseURL must be a string.")
        root = server_root(url)
        token = os.environ.get("LM_API_TOKEN") or ""
        configured_token = options.get("apiKey")
        if not token and isinstance(configured_token, str):
            if configured_token.startswith("{env:") and configured_token.endswith("}"):
                token = os.environ.get(configured_token[5:-1], "")
            elif not configured_token.startswith("{file:"):
                token = configured_token
        discovered, version = fetch_models(root, token, args.loaded_only)
        updated, added, removed, cleared = refresh(config, args.provider, discovered, root, args.set_default)
        if os.environ.get("LM_API_TOKEN"):
            updated["provider"][args.provider]["options"].setdefault("apiKey", "{env:LM_API_TOKEN}")
        print(f"Config: {path}\nLM Studio API: {version}\nModels: {len(discovered)}")
        for identifier in sorted(discovered):
            print(f"  {identifier}")
        print("Added: " + (", ".join(added) or "none"))
        print("Removed: " + (", ".join(removed) or "none"))
        if cleared:
            print("Cleared unavailable defaults: " + ", ".join(cleared))
        if config == updated:
            print("Already up to date.")
        elif args.dry_run:
            print("Preview only; no files changed.")
        else:
            backup = write_config(path, original, updated)
            print(f"Updated {path}")
            if backup:
                print(f"Backup: {backup}")
            print("Restart OpenCode, then use /models.")
        return 0
    except (SyncError, OSError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
