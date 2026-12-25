"""Generate a deterministic source-only archive for local verification."""
import argparse
from pathlib import Path
from zipfile import ZIP_STORED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
FILES = (
    '.github/workflows/ci.yml',
    '.github/workflows/ruby-reading-cli.yml',
    'CHANGELOG.md',
    'README.md',
    'VERSION',
    'bin/demo.rb',
    'bin/diario.rb',
    'docs/ENGENHARIA_REVERSA.md',
    'docs/PRIMEIRO_INCREMENTO.md',
    'docs/specs/001-resumo-semanal.md',
    'docs/specs/002-resumo-de-periodo.md',
    'docs/specs/002-resumo-geral-em-uma-passagem.md',
    'docs/specs/003-origem-existente-na-exportacao.md',
    'lib/reading_diary.rb',
    'lib/reading_diary/analytics.rb',
    'lib/reading_diary/catalog.rb',
    'lib/reading_diary/cli.rb',
    'lib/reading_diary/export.rb',
    'lib/reading_diary/storage.rb',
    'lib/reading_journal.rb',
    'test/reading_journal_test.rb',
    'test/test_analytics.rb',
    'test/test_catalog.rb',
    'test/test_cli.rb',
    'test/test_diary.rb',
    'test/test_export.rb',
    'test/test_storage.rb',
    'tools/benchmark.rb',
    'tools/package_source.py',
    'tools/verify_source.py',
)
VERSION = "0.1.1"


def build(output: Path) -> None:
    if (ROOT / "VERSION").read_text().strip() != VERSION:
        raise ValueError("invalid version")
    assets = []
    for name in FILES:
        path = ROOT / name
        if not path.is_file() or path.resolve() != path:
            raise ValueError(f"expected a regular source file: {name}")
        assets.append((name, path.read_bytes()))
    output.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(output, "x", compression=ZIP_STORED) as archive:
        for name, content in assets:
            entry = ZipInfo(name, (1980, 1, 1, 0, 0, 0))
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, content)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path,
                        default=ROOT / "dist" / f"diario-leitura-{VERSION}-source.zip")
    args = parser.parse_args()
    build(args.output)
    print(args.output)
