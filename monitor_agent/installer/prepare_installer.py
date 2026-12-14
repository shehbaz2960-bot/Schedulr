"""Stage only the two public configuration fields for the installer."""
import json
import re
import sys
from pathlib import Path


def prepare(agent_dir: Path) -> None:
    dist = agent_dir / "dist"
    exe = dist / "SchedulrAgent.exe"
    config = dist / "supabase.config.json"
    target = dist / "installer_payload" / "supabase.config.json"
    # Never leave a stale staged configuration after a failed preflight.
    target.unlink(missing_ok=True)
    if not exe.is_file():
        raise ValueError("Build SchedulrAgent.exe first.")
    with exe.open("rb") as handle:
        if handle.read(2) != b"MZ":
            raise ValueError("Agent output is not a Windows executable.")
    if not config.is_file():
        raise ValueError("The built agent's public configuration file is missing.")
    try:
        data = json.loads(config.read_text(encoding="utf-8-sig"))
    except (ValueError, UnicodeError):
        raise ValueError("The configuration is not valid JSON.") from None
    if not isinstance(data, dict):
        raise ValueError("Expected a JSON object in the configuration.")
    url = data.get("SUPABASE_URL")
    key = data.get("SUPABASE_PUBLISHABLE_KEY")
    if not isinstance(url, str) or not re.fullmatch(r"https://[a-z0-9-]+\.supabase\.co", url.rstrip("/")):
        raise ValueError("Invalid hosted Supabase URL.")
    if not isinstance(key, str) or not re.fullmatch(r"sb_publishable_[A-Za-z0-9_-]+", key):
        raise ValueError("A public sb_publishable_ key is required; never use a secret or service-role key.")
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(json.dumps({"SUPABASE_URL": url.rstrip("/"), "SUPABASE_PUBLISHABLE_KEY": key}, indent=2) + "\n", encoding="utf-8")
    print("PASS: Windows executable found and public configuration staged.")
    print("Open monitor_agent/installer/SchedulrAgent.iss in Inno Setup and compile.")


if __name__ == "__main__":
    try:
        prepare(Path(__file__).resolve().parent.parent)
    except (ValueError, OSError) as exc:
        # Do not print paths or untrusted configuration data from OS errors.
        print(str(exc) if isinstance(exc, ValueError) else "Unable to read or write installer files.", file=sys.stderr)
        sys.exit(1)
