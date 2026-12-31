"""Check macos-27-arm64/add-image-keys.sh with made-up keys and values."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parent.parent / "macos-27-arm64/add-image-keys.sh"
PMP = "Zq7"
DCP = "0badcafe"
SYSTEM = "S" * 43 + "="
CRYPTEX = "C" * 43 + "="
OTHER = "O" * 43 + "="
HEAD = "import <vmlab-host.wcl>\n\n"
LINES = f'''    pmp_clpc_name = "{PMP}"
    dcp_interface = "{DCP}"
    image_key "27.3.1" "system" {{ key = "{SYSTEM}" }}
    image_key "27.3.1" "os-cryptex" {{ key = "{CRYPTEX}" }}
'''
FILE = f"// From the Mac.\n{HEAD}host {{\n  apple {{\n{LINES}  }}\n}}\n"
NAMES = ["pmp_clpc_name", "dcp_interface", 'image_key "27.3.1" "system"', 'image_key "27.3.1" "os-cryptex"']


class AddImageKeysTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.file = self.root / "keys.wcl"
        self.file.write_text(FILE)
        self.config = self.root / "vmlab/config.wcl"

    def run_script(self, config=None):
        if config is not None:
            self.config.parent.mkdir(exist_ok=True)
            self.config.write_text(config)
        result = subprocess.run(
            ["bash", str(SCRIPT), str(self.file)],
            env={**os.environ, "XDG_CONFIG_HOME": str(self.root)},
            capture_output=True,
            text=True,
        )
        for value in (PMP, DCP, SYSTEM, CRYPTEX, OTHER):
            self.assertNotIn(value, result.stdout + result.stderr)
        return result

    def joined(self, config, added=NAMES, kept=()):
        """Join, check the names that are printed, and join a second time."""
        result = self.run_script(config)
        self.assertEqual(result.returncode, 0, result.stderr)
        said = result.stdout.splitlines()
        self.assertEqual([x[6:] for x in said if x.startswith("added ")], list(added))
        self.assertEqual([x[5:] for x in said if x.startswith("kept ")], list(kept))
        self.assertEqual(self.config.stat().st_mode & 0o777, 0o600)
        text = self.config.read_text()
        again = self.run_script()
        self.assertEqual(again.returncode, 0, again.stderr)
        self.assertIn("already", again.stdout)
        self.assertEqual(self.config.read_text(), text)
        return text

    def refused(self, config, *names):
        result = self.run_script(config)
        self.assertEqual(result.returncode, 1)
        self.assertEqual(self.config.read_text(), config)
        named = [x.strip() for x in result.stderr.splitlines() if x.startswith("  ")]
        self.assertEqual(named, list(names))

    def test_makes_the_configuration(self):
        self.assertEqual(self.joined(None), f"{HEAD}host {{\n  apple {{\n{LINES}  }}\n}}\n")

    def test_goes_into_the_apple_block(self):
        config = HEAD + 'host {\n  apple {\n    smc_osk = "x"\n  }\n}\n'
        want = HEAD + "host {\n  apple {\n" + LINES + '    smc_osk = "x"\n  }\n}\n'
        self.assertEqual(self.joined(config), want)

    def test_goes_into_the_host_block(self):
        config = HEAD + 'host {\n  vmlab_hv = "/opt/a//b"\n}\n'
        want = HEAD + "host {\n  apple {\n" + LINES + '  }\n  vmlab_hv = "/opt/a//b"\n}\n'
        self.assertEqual(self.joined(config), want)

    def test_makes_a_host_block(self):
        self.assertEqual(self.joined(HEAD), HEAD + "\nhost {\n  apple {\n" + LINES + "  }\n}\n")

    def test_blocks_on_one_line(self):
        text = self.joined(HEAD + 'host { apple { smc_osk = "x" } }\n')
        self.assertEqual(text, HEAD + "host { apple {\n" + LINES + '     smc_osk = "x" } }\n')

    def test_keeps_equal_values_in_another_layout(self):
        config = (
            HEAD + 'host {\n  apple {\n    dcp_interface="BADCAFE" // mine\n'
            f'    image_key "27.3.1"  "system" {{\n      key = "{SYSTEM}"\n    }}\n  }}\n}}\n'
        )
        text = self.joined(config, added=[NAMES[0], NAMES[3]], kept=[NAMES[1], NAMES[2]])
        self.assertIn('dcp_interface="BADCAFE" // mine', text)
        self.assertEqual(text.count("dcp_interface"), 1)

    def test_ignores_comments_and_other_blocks(self):
        config = HEAD + (
            f'// host {{ apple {{ dcp_interface = "1" }} }}\n/* apple {{ */\n'
            f'host {{\n  other {{ dcp_interface = "1" }}\n  apple {{\n    // pmp_clpc_name = "abc"\n  }}\n}}\n'
        )
        self.joined(config)

    def test_keeps_the_key_of_another_release(self):
        line = f'    image_key "28.0" "system" {{ key = "{OTHER}" }}\n'
        self.assertIn(line, self.joined(HEAD + "host {\n  apple {\n" + line + "  }\n}\n"))

    def test_refuses_each_other_value_by_name(self):
        for name, line in (
            (NAMES[0], 'pmp_clpc_name = "abc"'),
            (NAMES[1], 'dcp_interface = "1234"'),
            (NAMES[2], f'image_key "27.3.1" "system" {{ key = "{OTHER}" }}'),
            (NAMES[3], f'image_key "27.3.1" "os-cryptex" {{\n key = "{OTHER}"\n }}'),
        ):
            with self.subTest(name):
                self.refused(HEAD + f"host {{\n  apple {{\n    {line}\n  }}\n}}\n", name)

    def test_names_every_other_value(self):
        config = HEAD + 'host {\n  apple {\n    pmp_clpc_name = "abc"\n    dcp_interface = "1"\n  }\n}\n'
        self.refused(config, NAMES[0], NAMES[1])

    def test_a_file_with_one_value(self):
        self.file.write_text(HEAD + f'host {{\n  apple {{\n    pmp_clpc_name = "{PMP}"\n  }}\n}}\n')
        self.joined(HEAD, added=NAMES[:1])

    def test_refuses_a_file_without_values(self):
        self.file.write_text(HEAD)
        self.refused(HEAD)

    def test_refuses_a_missing_brace(self):
        self.refused(HEAD + "host {\n  apple {\n  }\n")

    def test_a_link_stays_a_link(self):
        real = self.root / "real.wcl"
        real.write_text(HEAD)
        self.config.parent.mkdir()
        self.config.symlink_to(real)
        self.assertEqual(self.run_script().returncode, 0)
        self.assertTrue(self.config.is_symlink())
        self.assertIn("dcp_interface", real.read_text())


if __name__ == "__main__":
    unittest.main()
