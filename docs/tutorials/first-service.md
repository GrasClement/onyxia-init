# Our first ready-to-use VS Code service

In this tutorial, we will start a VS Code service on an Onyxia datalab, let `init.sh` prepare
it, run a small Python project and ask a question to the AI model of the platform. We need an
account on the datalab and about 15 minutes. No key and no prior setup.

The names of the form fields come from the public chart of the service (read, 2026-12-25): a
datalab can show them translated or slightly different. The commands of steps 3 to 5 were run
on a pod (verified 2026-12-25).

## 1. Fill in the form

In the service catalog, we choose **Vscode-python** and open its configuration. We change three
things and leave the rest as it is:

| Section | Field | Value |
|---|---|---|
| AI Assistant | Enable AI assistant tools | on |
| Initialization scripts | Use a custom script (URL) | `https://raw.githubusercontent.com/<owner>/onyxia-init/main/init.sh` |
| Initialization scripts | Arguments for the custom script | `INIT_PROFILE=datalab` |

`<owner>` is the account name in the address of this repository.

The first line is the AI model of the platform, the second is the script that prepares the
service, the third tells the script which kind of service we want.

## 2. Start the service

We launch the service, wait until it is ready (one or two minutes, the script is working), then
open it with the password that Onyxia shows. VS Code appears in the browser, with a dark
theme: the script has set it.

## 3. Check that the script did its work

We open a terminal (menu **Terminal > New Terminal**) and type:

```bash
ls ~/.config/onyxia-init
```

Expected output:

```text
env.sh
```

The script writes this file at each start. If the terminal answers `No such file or directory`,
the script did not run: the address in step 1 has a typo.

## 4. Run a first Python project

```bash
cd ~/work
uv init hello
cd hello
uv run hello
```

The last line of the output is:

```text
Hello from hello!
```

`uv` created a project and its own Python environment, then ran the program. A warning about
`hardlink` above that line is harmless.

## 5. Ask the AI model of the platform

```bash
opencode run "Reply with exactly: pong"
```

The answer comes after a line that names the model:

```text
pong
```

The model runs on the datalab, and the platform had already given its key to the service. Typing
`opencode` alone opens the full-screen assistant.

## 6. Know what is lost

The files in `~/work` belong to this service: a new service starts with an empty folder. What we
want to keep goes to a Git repository or to the S3 storage before we delete the service.

## What we did

We started a service that prepares itself, and used Python and an AI model in it. The next
service needs only step 1. For the other profiles and their options, see
[Configure a service](../how-to/configure-a-service.md).
