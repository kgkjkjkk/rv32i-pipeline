from pathlib import Path
import subprocess, shutil, uuid

root = Path(__file__).resolve().parent
files = sorted((root / "rtl").rglob("*.v")) + [root / "tb/tb_rv32i_hazard_unit.v"]
def main():
    work = root / "build" / uuid.uuid4().hex
    work.mkdir(parents=True)
    def run(tool, *rest):
        args = [shutil.which(tool) or tool, *rest]
        result = subprocess.run(args, cwd=work, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, text=True, errors="replace")
        print(result.stdout)
        result.check_returncode()
        return result.stdout

    run("xvlog", "-i", root / "rtl/common", *files)
    run("xelab", "tb_rv32i_hazard_unit", "-s", "hazard")
    log = run("xsim", "hazard", "-runall")
    if "HAZARD_UNIT_PASS" not in log or "_FAIL" in log:
        raise SystemExit("Hazard test failed or incomplete")

if __name__ == "__main__":
    main()
