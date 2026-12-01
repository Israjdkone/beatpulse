#!/usr/bin/env python3
"""Back up and reset legacy scores before enabling authenticated accounts."""

import argparse
from contextlib import closing
import os
import sqlite3
import sys
from pathlib import Path

MIGRATION = "authenticated_accounts_reset_v1"


def migrate(database_path: Path, backup_path: Path) -> int:
    database_path = database_path.resolve(strict=True)
    if not database_path.is_file():
        raise ValueError("La base de datos no es un archivo.")
    if database_path == backup_path.resolve():
        raise ValueError("La copia no puede ser la base de datos original.")

    with closing(sqlite3.connect(database_path.as_uri() + "?mode=rw", uri=True)) as database:
        if database.execute("PRAGMA integrity_check").fetchone()[0] != "ok":
            raise ValueError("La base original no pasó la comprobación de integridad.")
        has_migrations = database.execute(
            "SELECT 1 FROM sqlite_master WHERE type='table' AND name='beatpulse_migrations'"
        ).fetchone()
        if has_migrations and database.execute(
            "SELECT 1 FROM beatpulse_migrations WHERE name = ?", (MIGRATION,)
        ).fetchone():
            raise ValueError("Esta migración ya se aplicó; no se borró ninguna puntuación.")

        count = database.execute("SELECT COUNT(*) FROM leaderboard").fetchone()[0]
        fd = os.open(backup_path, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
        os.close(fd)
        with closing(sqlite3.connect(backup_path)) as backup:
            database.backup(backup)
            if backup.execute("PRAGMA integrity_check").fetchone()[0] != "ok":
                raise ValueError("La copia de seguridad no pasó la comprobación de integridad.")
            if backup.execute("SELECT COUNT(*) FROM leaderboard").fetchone()[0] != count:
                raise ValueError("La copia de seguridad no coincide con la base original.")

        database.execute("BEGIN IMMEDIATE")
        try:
            current_count = database.execute("SELECT COUNT(*) FROM leaderboard").fetchone()[0]
            if current_count != count:
                raise ValueError("El ranking cambió durante la copia; detén el servidor y vuelve a intentarlo.")
            database.execute(
                "CREATE TABLE IF NOT EXISTS beatpulse_migrations (name TEXT PRIMARY KEY)"
            )
            database.execute("DELETE FROM leaderboard")
            database.execute("INSERT INTO beatpulse_migrations(name) VALUES (?)", (MIGRATION,))
            database.commit()
        except (sqlite3.Error, ValueError):
            database.rollback()
            raise
        return count


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--database", type=Path, required=True)
    parser.add_argument("--backup", type=Path, required=True)
    parser.add_argument("--confirm-server-stopped", action="store_true")
    args = parser.parse_args()
    if not args.confirm_server_stopped:
        parser.error("Detén el relay y confirma con --confirm-server-stopped.")
    try:
        count = migrate(args.database, args.backup)
    except (OSError, sqlite3.Error, ValueError) as error:
        print(f"Migración fallida: {error}", file=sys.stderr)
        return 1
    print(f"Copia verificada. Se eliminaron {count} puntuaciones antiguas; los perfiles se conservaron.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
