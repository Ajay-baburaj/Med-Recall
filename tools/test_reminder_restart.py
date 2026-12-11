"""Check an enabled MedRecall reminder on a disposable Android API 31 emulator."""
import argparse
import re
import subprocess
import time

PACKAGE = "app.medrecall.medrecall"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("serial", help="ADB emulator serial, for example emulator-5554")
    args = parser.parse_args()
    if not args.serial.startswith("emulator-"):
        parser.error("Use the dedicated test emulator. This check force-stops the app.")

    def shell(*command):
        return subprocess.check_output(
            ["adb", "-s", args.serial, "shell", *command], text=True, timeout=20
        )

    def triggers():
        return [
            int(match[1])
            for line in shell("dumpsys", "alarm").splitlines()
            if line.rstrip().endswith(PACKAGE + "}") and "RTC_WAKEUP #" in line
            if (match := re.search(r"\borigWhen (\d+)", line))
        ]

    expected = triggers()
    if len(expected) != 1:
        raise RuntimeError("Enable a daily reminder in the installed app before this check.")

    shell("am", "force-stop", PACKAGE)
    if triggers():
        raise AssertionError("Force-stop did not clear the alarm on this emulator.")
    shell("am", "start", "-W", "-n", f"{PACKAGE}/.MainActivity")

    deadline = time.monotonic() + 15
    while time.monotonic() < deadline:
        if triggers() == expected:
            print(f"Cold launch restored one alarm at the original trigger {expected[0]}.")
            return
        time.sleep(0.25)
    raise AssertionError(f"Expected trigger {expected}, found {triggers()} after cold launch.")


if __name__ == "__main__":
    main()
