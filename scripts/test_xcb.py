"""Self-test for xcb.sh, with a stand-in for xcodebuild and its own lock files.

    python3 -I -m unittest discover -s scripts -p 'test_xcb.py'
"""
import os
import subprocess
import tempfile
import time
import unittest

SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "xcb.sh")
UNIT = ["test", "-only-testing:EtokiTests/SomeTests"]
UI = ["test", "-only-testing:EtokiUITests/SomeUITests"]


class SlotTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.dir = temp.name
        self.main = os.path.join(self.dir, "main.lock")
        fakes = os.path.join(self.dir, "bin")
        os.mkdir(fakes)
        self.fake(os.path.join(fakes, "xcrun"),
                  'echo "    Etoki Side Slot (00000000-0000-0000-0000-000000000000) (Booted)"')
        self.builder = os.path.join(self.dir, "xcodebuild")
        self.fake(self.builder, 'echo "ran $*"; exit ${FAKE_STATUS:-0}')
        self.env = dict(os.environ, PATH=fakes + ":" + os.environ["PATH"], ETOKI_MAIN_LOCK=self.main,
                        ETOKI_SIDE_LOCK=os.path.join(self.dir, "side.lock"), ETOKI_XCODEBUILD=self.builder)

    def fake(self, path, body):
        with open(path, "w") as file:
            file.write("#!/bin/bash\n" + body + "\n")
        os.chmod(path, 0o755)

    def run_script(self, *args, **env):
        return subprocess.run([SCRIPT, *args], env=dict(self.env, **env), capture_output=True, text=True, timeout=20)

    def hold_main(self):
        ready = os.path.join(self.dir, "ready")
        holder = subprocess.Popen(["lockf", "-k", self.main, "sh", "-c", 'touch "$0"; exec sleep 30', ready])
        self.addCleanup(holder.wait)
        self.addCleanup(holder.terminate)
        while not os.path.exists(ready):
            time.sleep(0.02)
        return holder

    def test_a_free_main_slot_is_used(self):
        self.assertIn("name=iPhone 17 Pro,OS=26.5", self.run_script(*UNIT).stdout)

    def test_unit_tests_and_builds_go_beside_a_busy_main_slot(self):
        self.hold_main()
        for args in (UNIT, ["build"]):
            ran = self.run_script(*args).stdout
            self.assertIn("id=00000000", ran)
            self.assertIn("-jobs 4", ran)
        self.assertIn("-maximum-parallel-testing-workers 2", self.run_script(*UNIT).stdout)

    def test_ui_tests_wait_for_the_main_slot(self):
        for args in (UI, UNIT + UI[1:], ["test"], ["--main", "build"]):
            holder = self.hold_main()
            run = subprocess.Popen([SCRIPT, *args], env=self.env, stdout=subprocess.PIPE,
                                   stderr=subprocess.DEVNULL, text=True)
            with self.assertRaises(subprocess.TimeoutExpired, msg=args):
                run.wait(timeout=0.7)
            holder.terminate()
            self.assertIn("name=iPhone 17 Pro", run.communicate(timeout=10)[0])
            os.remove(os.path.join(self.dir, "ready"))

    def test_the_result_is_xcodebuilds(self):
        self.assertEqual(self.run_script("build", FAKE_STATUS="65").returncode, 65)

    def test_a_helper_left_running_does_not_keep_the_slot(self):
        self.fake(self.builder, "sleep 5 >/dev/null 2>&1 &")
        self.run_script(*UNIT)
        self.fake(self.builder, 'echo "ran $*"')
        self.assertIn("name=iPhone 17 Pro", self.run_script(*UNIT).stdout)

    def test_a_destination_is_refused(self):
        self.assertEqual(self.run_script("build", "-destination", "x").returncode, 64)


if __name__ == "__main__":
    unittest.main()
