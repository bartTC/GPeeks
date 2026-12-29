# Security

GPeeks reads files that other programs wrote and data from the network, and an
assistant can reach the running app. If you find a way to make it do something
its user did not ask for, that is a security problem, and the project wants to
hear of it.

## Reporting a problem

Please do not open a public issue for it. Use **Report a vulnerability** on the
[Security tab](https://github.com/bartTC/GPeeks/security) of the repository: the
report is then seen by the maintainer alone. Say what you did, what happened and
which build it was, and add the file if it takes one.

GPeeks has one maintainer and is made in spare time: there is no promised time
for an answer or a fix. A fix goes into `main` and into the next build.

## Which builds are fixed

The newest build the project published, and `main`. Older builds get no fixes.

## Where to look

- **Files.** A GPX file is read with Foundation's `XMLParser` and written by
  replacing parts of its text, as
  [Opening and saving a GPX file on the Mac](Documentation/reading-and-writing-gpx.md)
  says. An OpenStreetMap extract is read with a parser of GPeeks' own
  (`OSMData.swift`). A file that makes GPeeks read or write another file than
  the one opened, or run something, is a problem.
- **The network.** GPeeks loads map tiles, OpenStreetMap extracts and height
  tiles from the servers in
  [External services](Documentation/external-services.md). An answer from one of
  them that does more than fail to load is a problem.
- **The MCP server.** While "Enable MCP server" is on, the running app listens
  on a socket in `~/Library/Application Support/GPeeks` that only the user's own
  programs can open, and an assistant calls the tools in
  [GPeeks and an AI assistant: the MCP server](Documentation/mcp-server.md). A
  tool that reaches a file or a setting that document does not name, or a way
  for another user of the Mac to reach the socket, is a problem.

## What is not a security problem

A wrong time, distance, surface or opening hour is a bug: see
[Known issues](Documentation/known-issues.md), and
[open an issue](https://github.com/bartTC/GPeeks/issues) if it is not listed
there. A file that only makes GPeeks crash or hang is a bug too. What an
assistant does with what it reads from GPeeks is up to that assistant and its
maker.
