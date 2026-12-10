import csv
import importlib.util
import io
from pathlib import Path
import sqlite3
import tempfile
import unittest

spec = importlib.util.spec_from_file_location("catalog_builder", Path(__file__).with_name("build-catalog-index.py"))
builder = importlib.util.module_from_spec(spec)
spec.loader.exec_module(builder)


class CatalogIndexTests(unittest.TestCase):
    def csv(self, rows):
        output = io.StringIO()
        writer = csv.writer(output)
        writer.writerow(["Text#", "Type", "Title", "Authors", "Language", "Subjects", "Bookshelves"])
        writer.writerows(rows)
        return output.getvalue().encode()

    def test_official_schema_handles_multiline_unicode_and_excludes_audio(self):
        data = self.csv([[1342, "Text", "Pride and\nPrejudice", "Austen, Jane", "en", "Love stories", "Fiction"],
                         [100, "Text", "Życie", "Żeromski, Stefan", "pl", "Fiction", ""],
                         [200, "Sound", "Audio only", "Author", "en", "", ""]])
        with tempfile.TemporaryDirectory() as directory:
            target = Path(directory) / "Gutenberg.sqlite"
            result = builder.build_index(data, target)
            self.assertEqual(result["count"], "2")
            with sqlite3.connect(target) as db:
                self.assertEqual(db.execute("PRAGMA integrity_check").fetchone()[0], "ok")
                self.assertEqual(db.execute("SELECT title FROM books WHERE id=1342").fetchone()[0], "Pride and Prejudice")
                self.assertEqual(db.execute("SELECT rowid FROM search WHERE search MATCH ?", ('authors : ("Zeromski"*)',)).fetchone()[0], 100)
                self.assertEqual(db.execute("SELECT rowid FROM search WHERE search MATCH ?", ('("Pride"* AND "Prejudice"*) AND subjects : ("love stories"*)',)).fetchone()[0], 1342)

    def test_failed_refresh_preserves_existing_snapshot(self):
        with tempfile.TemporaryDirectory() as directory:
            target = Path(directory) / "Gutenberg.sqlite"
            target.write_bytes(b"existing snapshot")
            with self.assertRaises(ValueError):
                builder.build_index(self.csv([[1, "Sound", "Audio", "", "", "", ""]]), target)
            self.assertEqual(target.read_bytes(), b"existing snapshot")
            self.assertFalse(target.with_suffix(".building").exists())

    def test_schema_changes_fail_with_a_readable_error(self):
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaisesRegex(ValueError, "schema changed"):
                builder.build_index(b"Unexpected,Columns\n1,2\n", Path(directory) / "Gutenberg.sqlite")


if __name__ == "__main__":
    unittest.main()
