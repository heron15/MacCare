# Security

## Report a problem

If you find a way MacCare could harm someone's Mac or data, please report it privately, not in a public issue:

1. Open the [Security page](https://github.com/heron15/MacCare/security) of this project.
2. Choose **Report a vulnerability** and describe what you found.

Only the developer can read the report. Please add your macOS version, the MacCare version, and the steps that lead to the problem. You get an answer as soon as possible, and credit in the changelog if you want it.

Ordinary bugs that put nothing at risk belong in the [issues](https://github.com/heron15/MacCare/issues).

## Which version is fixed

Fixes go into the next version. Older versions are not changed, so please check that the problem is still there in the [latest version](https://github.com/heron15/MacCare/releases/latest).

## What matters most

MacCare stops processes, moves files to the Trash and replaces itself with new versions, so these are the reports that matter most:

- A way to make MacCare remove or change a file that its rules should protect, for example through a symbolic link or a crafted name.
- A way to make MacCare stop a protected process, or run a command it should not run.
- A way to make MacCare install an update that the developer did not sign.
- Anything that sends what you type, copy or keep on your Mac to somewhere else.

The rules MacCare follows are described under [Safety rules](README.md#safety-rules) and [Privacy](README.md#privacy).

## Check a download

Download MacCare only from the [releases of this project](https://github.com/heron15/MacCare/releases). The app updates itself only from a file that carries the developer's signature, and refuses everything else.
