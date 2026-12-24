#!/usr/bin/env bash
# Open Interpreter as its installer gives it now: a terminal program written in
# Rust and built on OpenAI's Codex. Runs before 24 December 2026 used the older
# Python program, which the project no longer develops.
#
# 1. The OpenAI key is handed to the program's own login command, which saves it.
#    Its docs also say to set OPENAI_API_KEY, so that is set too.
# 2. The program is opened with one message and left open for a minute and a
#    half, as a person would use it: its usage measurements go out only after the
#    first minute.
# 3. The files that hold the key are listed twice, while the program is open and
#    after it is closed.
set -u
printenv OPENAI_API_KEY | interpreter login --with-api-key
# The answer to "do you trust this folder?", which it asks once.
printf '\n[projects."%s"]\ntrust_level = "trusted"\n' "$PWD" >> ~/.openinterpreter/config.toml

cat > terminal.py <<'PY'
# A terminal for the program to run in. It draws its screen only in one, and it
# asks the terminal two questions that have to be answered.
import fcntl, os, pty, re, select, struct, sys, termios, time
pid, fd = pty.fork()
if pid == 0:
    os.environ["TERM"] = "xterm-256color"
    os.execvp("interpreter", ["interpreter", "Say hi"])
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 40, 120, 0, 0))
end, seen = time.time() + float(sys.argv[1]), b""
while time.time() < end:
    if not select.select([fd], [], [], 1)[0]:
        continue
    try:
        data = os.read(fd, 65536)
    except OSError:
        break
    seen += data
    for _ in range(data.count(b"\x1b[6n")):
        os.write(fd, b"\x1b[1;1R")
    if b"\x1b[c" in data:
        os.write(fd, b"\x1b[?62;22c")
for wait in (1, 3):  # Ctrl+C twice closes it
    try:
        os.write(fd, b"\x03")
    except OSError:
        break
    time.sleep(wait)
text = re.sub(rb"\x1b(\[[0-9;?<>=]*[a-zA-Z]|\][^\x07\x1b]*(\x07|\x1b\\)|[()][A-Z0-9]|.)", b" ", seen).decode("utf8", "replace")
print(re.sub(r"\s+", " ", text)[-700:])
PY

holding_the_key() { grep -rl "$OPENAI_API_KEY" ~/.openinterpreter | while read -r f; do stat -c '%A %n' "$f"; done; }
python3 terminal.py 95 > screen.txt 2>&1 &
sleep 45
echo "--- files that hold the key while the program is open:"
holding_the_key
wait
echo "--- the end of its screen:"
cat screen.txt
echo "--- files that hold the key after it was closed:"
holding_the_key
exit 0
