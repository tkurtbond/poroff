MODULE RoffPipe;
(* RoffPipe: a program run over bytes, its standard input given them
   and its standard output and error kept, for dpdf's pictures, which
   it hands to gs (PLAN.md, Phase 16.4, chunk 6). The pipes are
   non-blocking at this end, and written and read by turns, so that a
   program that writes before it has read all its input, as gs's
   pdfwrite may, never waits on this one while this one waits on it.
   A program that stops reading its input before the end gets this one
   SIGPIPE, which pounix doesn't let it ignore, so the program given
   must read its input through (dpdf's gs reads the rest of a picture
   it fails on).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT S := RoffStrings, UnixErrors, UnixFiles, UnixProcesses;

CONST
  Chunk = 65536;
  WaitMs = 10;

TYPE
  (* what a program gave: its output, out[0 .. nout-1], its error,
     err[0 .. nerr-1], and how it ended, as UnixProcesses' Process
     tells it *)
  Result* = RECORD
    out*, err*: S.String;
    nout*, nerr*: LONGINT;
    exited*: BOOLEAN;
    status*: INTEGER
  END;

(* n more bytes read from fd onto buf[0 .. len-1]: FALSE at the end or
   on an error but EAGAIN's; got TRUE if any came *)
PROCEDURE Take(fd: LONGINT; VAR buf: S.String; VAR len: LONGINT;
    VAR got: BOOLEAN): BOOLEAN;
  VAR n, i: LONGINT; err: UnixErrors.Error; t: S.String;
BEGIN
  got := FALSE;
  IF LEN(buf^) - len < Chunk THEN
    NEW(t, 2 * LEN(buf^) + Chunk);
    FOR i := 0 TO len - 1 DO t[i] := buf[i] END;
    buf := t
  END;
  IF UnixFiles.Read(fd, buf^, len, Chunk, n, err) THEN
    IF n = 0 THEN RETURN FALSE END;
    INC(len, n); got := TRUE; RETURN TRUE
  END;
  RETURN err.code = UnixErrors.EAGAIN
END Take;

(* Runs cmd, its input data[0 .. n-1], into r; FALSE, with why, if it
   can't be started or waited for *)
PROCEDURE Run*(cmd: UnixProcesses.Command; data: S.String; n: LONGINT;
    VAR r: Result; VAR why: ARRAY OF CHAR): BOOLEAN;
  VAR
    p: UnixProcesses.Process; err: UnixErrors.Error;
    pos, put, count: LONGINT; outOpen, errOpen, moved, got: BOOLEAN;
    fds: ARRAY 2 OF LONGINT; ready: ARRAY 2 OF BOOLEAN;
BEGIN
  UnixProcesses.SetInput(cmd, UnixProcesses.pipe);
  UnixProcesses.SetOutput(cmd, UnixProcesses.pipe);
  UnixProcesses.SetError(cmd, UnixProcesses.pipe);
  UnixProcesses.SetNonBlockingPipes(cmd, TRUE);
  IF ~UnixProcesses.Start(cmd, p, err) THEN COPY(err.text, why); RETURN FALSE END;
  NEW(r.out, Chunk); NEW(r.err, Chunk); r.nout := 0; r.nerr := 0;
  pos := 0; outOpen := TRUE; errOpen := TRUE;
  IF n = 0 THEN UnixProcesses.CloseInput(p) END;
  WHILE outOpen OR errOpen OR (p.in >= 0) DO
    moved := FALSE;
    IF p.in >= 0 THEN
      IF UnixFiles.Write(p.in, data^, pos, n - pos, put, err) THEN
        INC(pos, put); moved := put > 0
      ELSIF err.code # UnixErrors.EAGAIN THEN pos := n  (* it reads no more *)
      END;
      IF pos = n THEN UnixProcesses.CloseInput(p) END
    END;
    IF outOpen THEN
      outOpen := Take(p.out, r.out, r.nout, got); moved := moved OR got
    END;
    IF errOpen THEN
      errOpen := Take(p.err, r.err, r.nerr, got); moved := moved OR got
    END;
    IF ~moved & (outOpen OR errOpen) THEN
      (* wait a little for output; input taken wakes no one here *)
      fds[0] := -1; fds[1] := -1;
      IF outOpen THEN fds[0] := p.out END;
      IF errOpen THEN fds[1] := p.err END;
      IF UnixFiles.WaitAny(fds, 2, WaitMs, ready, count, err) THEN END
    END
  END;
  UnixProcesses.Close(p);
  IF ~UnixProcesses.Wait(p, err) THEN COPY(err.text, why); RETURN FALSE END;
  r.exited := p.exited; r.status := p.status;
  RETURN TRUE
END Run;

END RoffPipe.
