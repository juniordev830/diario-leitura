"""Compare two archives and exercise the CLI from a new extraction."""
import hashlib
import json
import subprocess
import tempfile
from pathlib import Path
from zipfile import ZipFile

from package_source import FILES, build


def main() -> None:
    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        first, second = root / "a.zip", root / "b.zip"
        build(first)
        build(second)
        payload = first.read_bytes()
        if payload != second.read_bytes():
            raise RuntimeError("archives differ")
        source = root / "source"
        with ZipFile(first) as archive:
            if archive.testzip() or archive.namelist() != sorted(FILES):
                raise RuntimeError("invalid archive")
            archive.extractall(source)

        def ruby(*args):
            return subprocess.check_output(["ruby", *args], cwd=source, text=True)

        print(ruby("-Itest", "-e", 'Dir["test/test_*.rb"].sort.each { |f| require File.expand_path(f) }'))
        print(ruby("-Itest", "test/reading_journal_test.rb"))
        print(ruby("bin/demo.rb"))
        diary = str(root / "diary.json")
        ruby("bin/diario.rb", "add", diary, "demo", "Fictício", "100")
        ruby("bin/diario.rb", "read", diary, "demo", "2026-12-25", "25", "Nota fictícia")
        original = Path(diary).read_bytes()
        backup = str(root / "copy.json")
        ruby("bin/diario.rb", "backup", diary, backup)
        if Path(backup).read_bytes() != original or Path(diary).read_bytes() != original:
            raise RuntimeError("data changed during backup")
        report = str(root / "report.json")
        ruby("bin/diario.rb", "export", diary, "json", "daily", report)
        if json.loads(Path(report).read_text()) != {"2026-12-25": 25}:
            raise RuntimeError("wrong daily report")
        print(f"Source ZIP: {len(payload)} bytes SHA-256 {hashlib.sha256(payload).hexdigest()}")


if __name__ == "__main__":
    main()
