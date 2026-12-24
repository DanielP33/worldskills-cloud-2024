"""Offline regression tests: bash helpers are invoked with mock network/load commands."""
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
ROUTE = (ROOT / "scripts" / "route-check.sh").read_text(encoding="utf-8")
STRESS = (ROOT / "scripts" / "stress-test.sh").read_text(encoding="utf-8")

MOCK_PING = """
ping() {
  case "${@: -1}" in
    172.16.0.100|172.16.144.100|172.16.144.101) return 1 ;;
    *) return 0 ;;
  esac
}
"""
MOCK_STRESS = """
nproc() { echo 4; }
stress-ng() { printf 'MOCK args='; printf '%s|' "$@"; echo; }
exec() { "$@"; }
"""


class HelpersTests(unittest.TestCase):
    def run_helper(self, source, args, mock, expected):
        result = subprocess.run(
            ["bash", "-s", "--", *args],
            input=mock + source,
            capture_output=True,
            text=True,
            timeout=3,
            check=False,
        )
        self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
        return result

    def test_bash_syntax(self):
        for name, script in [("route-check", ROUTE), ("stress-test", STRESS)]:
            with self.subTest(name=name):
                result = subprocess.run(
                    ["bash", "-n"], input=script, capture_output=True, text=True, timeout=3
                )
                self.assertEqual(result.returncode, 0, result.stderr)

    def test_route_default(self):
        result = self.run_helper(ROUTE, [], MOCK_PING, 0)
        self.assertIn("11 passed, 0 failed, 1 skipped", result.stdout)

    def test_route_expected_internet(self):
        result = self.run_helper(ROUTE, ["--expect-internet"], MOCK_PING, 0)
        self.assertIn("12 passed, 0 failed, 0 skipped", result.stdout)

    def test_route_unexpected_internet(self):
        result = self.run_helper(ROUTE, ["--expect-no-internet"], MOCK_PING, 1)
        self.assertIn("11 passed, 1 failed, 0 skipped", result.stdout)

    def test_route_expected_no_internet(self):
        mock = MOCK_PING.replace("172.16.144.101)", "172.16.144.101|8.8.8.8)")
        result = self.run_helper(ROUTE, ["--expect-no-internet"], mock, 0)
        self.assertIn("12 passed, 0 failed, 0 skipped", result.stdout)

    def test_route_positive_mismatch_fails(self):
        mock = MOCK_PING.replace("172.16.144.101)", "172.16.144.101|10.0.0.100)")
        result = self.run_helper(ROUTE, [], mock, 1)
        self.assertIn("10 passed, 1 failed, 1 skipped", result.stdout)

    def test_route_ping_error_not_false_success(self):
        result = self.run_helper(ROUTE, [], "ping() { return 2; }\n", 1)
        self.assertIn("0 passed, 11 failed, 1 skipped", result.stdout)

    def test_route_bad_args(self):
        for args in [["--bad"], [""], ["--expect-internet", "extra"]]:
            with self.subTest(args=args):
                result = self.run_helper(ROUTE, args, MOCK_PING, 2)
                self.assertIn("Usage:", result.stderr)

    def test_route_help(self):
        result = self.run_helper(ROUTE, ["--help"], MOCK_PING, 0)
        self.assertIn("Usage:", result.stdout)

    def test_route_missing_ping(self):
        result = self.run_helper(ROUTE, [], "command() { return 1; }\n", 2)
        self.assertIn("ping is required", result.stderr)

    def test_stress_valid_args(self):
        cases = [([],70), (["0"],0), (["49"],49), (["50"],50), (["75"],75), (["100"],100)]
        for args, value in cases:
            with self.subTest(args=args):
                result = self.run_helper(STRESS, args, MOCK_STRESS, 0)
                self.assertIn(
                    f"MOCK args=--cpu|4|--cpu-method|prime|--cpu-load|{value}|", result.stdout
                )

    def test_stress_invalid_args_do_not_call_load(self):
        cases = [["bad"], ["101"], ["-1"], ["50.5"], ["00070"], [""],
                 ["99999999999999999999"], ["70","extra"]]
        for args in cases:
            with self.subTest(args=args):
                result = self.run_helper(STRESS, args, MOCK_STRESS, 2)
                self.assertNotIn("MOCK args=", result.stdout)

    def test_stress_help(self):
        result = self.run_helper(STRESS, ["--help"], MOCK_STRESS, 0)
        self.assertIn("Usage:", result.stdout)
        self.assertNotIn("MOCK args=", result.stdout)

    def test_stress_missing_dependency(self):
        result = self.run_helper(STRESS, [], "command() { return 1; }\n", 2)
        self.assertIn("required", result.stderr)

    def test_stress_invalid_cpu_count(self):
        result = self.run_helper(STRESS, [], MOCK_STRESS.replace("echo 4", "echo bad"), 2)
        self.assertIn("CPU count", result.stderr)
        self.assertNotIn("MOCK args=", result.stdout)

    def test_stress_nproc_failure(self):
        self.run_helper(STRESS, [], MOCK_STRESS.replace("echo 4", "return 1"), 2)

    def test_stress_propagates_child_error(self):
        failing = MOCK_STRESS.replace("echo; }", "echo; return 7; }")
        self.run_helper(STRESS, [], failing, 7)


if __name__ == "__main__":
    unittest.main()
