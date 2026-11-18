#!/bin/bash
# Runs a command with a time limit: Tools/time-limit.sh <seconds> <command> [args...]
#
# When time runs out it stops the command and everything the command started (its process group), then
# exits 124. Use it instead of `perl -e 'alarm N; exec @ARGV'`, which stops only the command itself: on
# 2026-11-18 three swiftc runs under alarm left their swift-frontend compilers running on their own, and
# they took 245 GB between them and froze the Mac (docs/lessons.md). macOS has no `timeout` binary.
set -u
if [ $# -lt 2 ]; then
  echo "usage: Tools/time-limit.sh <seconds> <command> [args...]" >&2
  exit 2
fi
exec perl -e '
  my $seconds = shift;
  my $pid = fork();
  die "fork: $!" unless defined $pid;
  if ($pid == 0) { setpgrp(0, 0); exec { $ARGV[0] } @ARGV; exit 127; }
  setpgrp($pid, $pid);
  $SIG{ALRM} = sub {
    print STDERR "time-limit: stopped after ${seconds}s: @ARGV\n";
    kill "-TERM", $pid; sleep 2; kill "-KILL", $pid;
    waitpid($pid, 0); exit 124;
  };
  for my $sig (qw(INT TERM HUP)) { $SIG{$sig} = sub { kill "-TERM", $pid; sleep 1; kill "-KILL", $pid; exit 130; }; }
  alarm $seconds;
  waitpid($pid, 0);
  exit($? & 127 ? 128 + ($? & 127) : $? >> 8);
' "$@"
