MODULE addbib;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* addbib: records added to a bibliographic database, a field at a
   time, from what is typed at its prompts.

   Ported from heirloom-doctools' refer/addbib.c, at 2e9b0c6, under
   its licence, the Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE). Its header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "addbib.c	1.5	05/06/02 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Sccsid @(#)addbib.c	1.3 (gritter) 10/22/05

   What addbib does, as the C's:
   - addbib [-p promptfile] [-a] database: the options are the
     arguments beginning -, judged by their second byte (so -pX is -p,
     and -p takes the next argument as its file); -p needs two more
     arguments, -a one, and after the options only the database may
     follow. Each complaint, then the usage, is on standard output,
     with status 1. A database that can't be opened to append to gets
     perror's message, and status 1.
   - The prompts are on standard output. "Instructions? " first: an
     answer beginning y or Y gets them.
   - Each record begins with a blank line in the database. Each field
     of the skeleton (Author, Title, ... Keywords, or a promptfile's
     "prompt<TAB>key" lines, at most 50) is prompted for, its prompt
     followed by a tab: an empty line leaves the field out; any other
     is written after the field's key and a blank, its trailing white
     space trimmed. A line "-" goes back a field ("Too far back." at
     the first). A line ending in a backslash goes on over the lines
     after it, each prompted by "> ", each written with its backslash
     made a newline, until one without; if the first begins with a
     backslash it is not written, nor is the key, so the lines after
     it can be fields of any key. End of input at a field ends the
     fields.
   - Without -a, " Abstract: (ctrl-d to end)", then every line to the
     end of input, as it is, "%X " before the first that doesn't begin
     with %.
   - "Continue? ": an answer beginning q or n ends addbib, status 0;
     one beginning e or v runs its first word as an editor (vi... with
     +$) on the database, and asks again; any other begins a record.
     End of input at a field or the abstract is cleared, as clearerr
     clears it, so on a terminal a ctrl-D ends the fields or the
     abstract and addbib reads on.

   What poroff does differently (PLAN.md, Phase 13.2):
   - End of input at "Continue?" is a q (#4a): the C keeps the line
     read before and, unless that began with q or n, loops for ever,
     appending a blank line each time. End of input in a field's
     continued lines ends the field, where the C writes the line
     before again (decision 11).
   - An editor that can't be run gets "addbib: ", its name and the
     system's message, and "Continue?" is asked again; the C's child
     goes on as a second addbib reading the same input. The database
     is opened again after the editor into the descriptor the records
     are written by, where the C writes them through the stream it
     closed (decision 11). SIGINT and SIGQUIT are ignored while the
     editor runs, as in the C (pounix's IgnoreInterrupts, #1b).
   - A promptfile's prompts and keys may be of any length, where the
     C overruns 20 and 5 bytes; the 51st entry is refused before it is
     stored, where the C writes it past the table; a last line with no
     newline ends there, where the C reads on past it (decision 11).
   - Lines are read whole, where the C takes more than BUFSIZ bytes as
     several (#4b of Phase 13.1); a line is taken up to a 0X in it, as
     the C's strlen takes it, and a line of one byte is no backslash's,
     where the C reads before it (decision 11). *)

IMPORT S := RoffStrings, RoffInput, RoffOut, RoffDiag, RoffArgs,
  UnixErrors, UnixFiles, UnixProcesses;

CONST
  MaxEnt = 50;	(* a promptfile's entries, at most, as MAXENT *)
  Mode = 1B6H;	(* 666 octal, as fopen's "a" makes a file, less the umask *)

TYPE
  Entry = RECORD
    prompt, key: S.String
  END;
  Skeleton = POINTER TO ARRAY OF Entry;

VAR
  skel: Skeleton; entries: LONGINT;
  abstract: BOOLEAN;	(* the abstract asked for, as without -a *)
  db: S.String;	(* the database's name *)
  fd: LONGINT;	(* the database, open to append to *)
  failed: BOOLEAN; werr: UnixErrors.Error;	(* a write that failed *)
  in: RoffInput.Reader;
  line: S.String; len: LONGINT;	(* the line read, len its bytes *)

PROCEDURE Puts(s-: ARRAY OF CHAR);
BEGIN RoffOut.String(s); RoffOut.Ln
END Puts;

PROCEDURE Usage;
BEGIN
  Puts("Usage:  addbib [-p promptfile] [-a] database");
  RoffOut.Char(09X); Puts("-p: the promptfile defines alternate fields");
  RoffOut.Char(09X); Puts("-a: don't include prompting for the abstract");
  RoffOut.Ln;
  RoffDiag.Exit(1)
END Usage;

(* perror's message for err, about what, on standard error *)
PROCEDURE Perror(VAR err: UnixErrors.Error; what-: ARRAY OF CHAR);
BEGIN
  UnixErrors.SetSystem(err, err.code, what);
  RoffDiag.Start; RoffDiag.String(err.text); RoffDiag.Ln; RoffDiag.End
END Perror;

(* s[0, n) appended to the database; a failure is kept for the end of
   the record, as stdio's error flag *)
PROCEDURE PutN(VAR s: ARRAY OF CHAR; n: LONGINT);
  VAR pos, w: LONGINT;
BEGIN
  pos := 0;
  WHILE ~failed & (pos < n) DO
    IF UnixFiles.Write(fd, s, pos, n - pos, w, werr) & (w > 0) THEN INC(pos, w)
    ELSE failed := TRUE
    END
  END
END PutN;

PROCEDURE Put(s-: ARRAY OF CHAR);
  VAR t: S.String;
BEGIN
  t := S.New(s); PutN(t^, S.Length(t^))
END Put;

(* A line of standard input in line, up to a 0X in it, as fgets and
   strlen take it; FALSE at the end, which stays until cleared *)
PROCEDURE GetLine(): BOOLEAN;
  VAR n: LONGINT;
BEGIN
  RoffOut.Flush;	(* the prompt seen first, as stdio flushes it *)
  IF ~RoffInput.ReadLine(in, line, len) THEN RETURN FALSE END;
  n := 0;
  WHILE (n < len) & (line[n] # 0X) DO INC(n) END;
  line[n] := 0X; len := n;
  RETURN TRUE
END GetLine;

(* Whether the line ends in a backslash, its newline after it, as the
   C's line[strlen(line)-2] *)
PROCEDURE Continued(): BOOLEAN;
BEGIN
  RETURN (len >= 2) & (line[len - 2] = "\")
END Continued;

(* The line with its backslash made its end, as the C's line[n-2] =
   '\n', line[n-1] = 0 *)
PROCEDURE CutBackslash;
BEGIN
  line[len - 2] := 0AX; line[len - 1] := 0X; DEC(len)
END CutBackslash;

(* The line with its trailing white space made one newline (trim) *)
PROCEDURE Trim(): S.String;
  VAR n: LONGINT; t: S.String;
BEGIN
  n := len;
  WHILE (n > 0) & S.IsSpace(line[n - 1]) DO DEC(n) END;
  t := S.Sub(line^, 0, n);
  RETURN S.Concat(t^, 0AX)
END Trim;

PROCEDURE Instruct;
BEGIN
  RoffOut.Ln;
  Puts("Addbib will prompt you for various bibliographic fields.");
  Puts("If you don't need a particular field, just hit RETURN,");
  RoffOut.Char(09X); Puts("and that field will not appear in the output file.");
  Puts("If you want to return to previous fields in the skeleton,");
  RoffOut.Char(09X); Puts("a single minus sign will go back a field at a time.");
  RoffOut.Char(09X); Puts("(This is the best way to input multiple authors.)");
  Puts("If you have to continue a field or add an unusual field,");
  RoffOut.Char(09X); Puts("a trailing backslash will allow a temporary escape.");
  Puts("Finally, (without -a) you will be prompted for an abstract");
  Puts("Type in as many lines as you need, and end with a ctrl-d.");
  Puts("To quit, type `q' or `n' when asked if you want to continue.");
  Puts("To edit the database, type `edit', `vi', or `ex' instead.")
END Instruct;

(* The skeleton read from the promptfile name (rd_skel) *)
PROCEDURE ReadSkeleton(name: S.String);
  VAR r: RoffInput.Reader; err: UnixErrors.Error; s: S.String;
    n, i, j, entry: LONGINT;
BEGIN
  IF ~RoffInput.Open(name^, r, err) THEN
    RoffDiag.Start; RoffDiag.String("Promptfile "); RoffDiag.String(err.text);
    RoffDiag.Ln; RoffDiag.End;
    RoffDiag.Exit(1)
  END;
  NEW(skel, MaxEnt); entry := 0; s := NIL;
  WHILE RoffInput.ReadLine(r, s, n) DO
    i := 0;
    WHILE (i < n) & (s[i] # 09X) & (s[i] # 0AX) DO INC(i) END;
    IF (i = n) OR (s[i] = 0AX) THEN
      RoffDiag.Start;
      RoffDiag.String("No tabs between promptfile fields."); RoffDiag.Ln;
      RoffDiag.String("Format: prompt-string <TAB> %key"); RoffDiag.Ln;
      RoffDiag.End;
      RoffDiag.Exit(1)
    END;
    IF entry >= MaxEnt THEN
      RoffDiag.Start; RoffDiag.String("Too many entries in promptfile.");
      RoffDiag.Ln; RoffDiag.End;
      RoffDiag.Exit(1)
    END;
    j := i + 1;
    WHILE (j < n) & (s[j] # 0AX) DO INC(j) END;
    skel[entry].prompt := S.Sub(s^, 0, i);
    skel[entry].key := S.Sub(s^, i + 1, j - i - 1);
    INC(entry)
  END;
  RoffInput.Close(r);
  entries := entry
END ReadSkeleton;

(* The first word of the line run as an editor on the database, which
   is closed while it runs and opened again after (bibedit) *)
PROCEDURE Edit;
  VAR i: LONGINT; word: S.String; cmd: UnixProcesses.Command;
    p: UnixProcesses.Process; err: UnixErrors.Error;
BEGIN
  i := 0;
  WHILE (i < len) & ~S.IsSpace(line[i]) DO INC(i) END;
  word := S.Sub(line^, 0, i);
  UnixFiles.Close(fd);
  RoffOut.Flush;
  cmd := UnixProcesses.NewCommand(word^);
  IF (word[0] = "v") & (word[1] = "i") THEN UnixProcesses.Add(cmd, "+$") END;
  UnixProcesses.Add(cmd, db^);
  IF UnixProcesses.Start(cmd, p, err) THEN
    (* the editor has the terminal: a ^C or ^\ there ends it, not
       addbib, as the C's bibedit ignores them while it waits *)
    UnixProcesses.IgnoreInterrupts;
    IF UnixProcesses.Wait(p, err) THEN END;
    UnixProcesses.RestoreInterrupts;
    UnixProcesses.Close(p)
  ELSE
    UnixErrors.SetSystem(err, err.code, word^);
    RoffDiag.Start; RoffDiag.String("addbib: "); RoffDiag.String(err.text);
    RoffDiag.Ln; RoffDiag.End
  END;
  IF ~UnixFiles.OpenWrite(db^, {UnixFiles.create, UnixFiles.append}, Mode, fd, err) THEN
    Perror(err, db^);
    RoffDiag.Exit(1)
  END
END Edit;

(* The field i's line, written to the database *)
PROCEDURE Field(i: LONGINT);
  VAR t: S.String;
BEGIN
  IF Continued() THEN
    IF line[0] # "\" THEN
      CutBackslash; t := Trim();
      Put(skel[i].key^); Put(" "); Put(t^)
    END;
    RoffOut.String("> ");
    LOOP
      (* the end of input ends the field (decision 11) *)
      IF ~GetLine() THEN EXIT END;
      IF Continued() THEN
        CutBackslash; t := Trim(); Put(t^);
        RoffOut.String("> ")
      ELSE
        t := Trim(); Put(t^);
        EXIT
      END
    END
  ELSIF line[0] # 0AX THEN
    t := Trim();
    Put(skel[i].key^); Put(" "); Put(t^)
  END
END Field;

(* Records added until q, n or the end of input at "Continue?" *)
PROCEDURE AddBib;
  VAR i: LONGINT; first: BOOLEAN;
BEGIN
  RoffOut.String("Instructions? ");
  IF GetLine() & ((line[0] = "y") OR (line[0] = "Y")) THEN Instruct END;
  LOOP
    RoffOut.Ln; Put(0AX);
    i := 0;
    WHILE i < entries DO
      RoffOut.String(skel[i].prompt^); RoffOut.Char(09X);
      IF ~GetLine() THEN RoffInput.ClearEof(in); i := entries
      ELSE
        IF (line[0] = "-") & (line[1] = 0AX) THEN
          DEC(i, 2);
          IF i < -1 THEN Puts("Too far back."); INC(i) END
        ELSE
          Field(i)
        END;
        INC(i)
      END
    END;
    IF abstract THEN
      Puts(" Abstract: (ctrl-d to end)");
      first := TRUE;
      WHILE GetLine() DO
        IF first & (line[0] # "%") THEN Put("%X "); first := FALSE END;
        PutN(line^, len)
      END;
      RoffInput.ClearEof(in)
    END;
    IF failed THEN Perror(werr, db^); RoffDiag.Exit(1) END;
    LOOP
      RoffOut.Ln; RoffOut.String("Continue? ");
      IF ~GetLine() THEN RETURN END;	(* as q (#4a) *)
      IF (line[0] = "e") OR (line[0] = "v") THEN Edit
      ELSIF (line[0] = "q") OR (line[0] = "n") THEN RETURN
      ELSE EXIT
      END
    END
  END
END AddBib;

PROCEDURE Default(i: LONGINT; prompt, key: ARRAY OF CHAR);
BEGIN
  skel[i].prompt := S.New(prompt); skel[i].key := S.New(key)
END Default;

VAR
  k: INTEGER; a: S.String; err: UnixErrors.Error;

BEGIN
  NEW(skel, 10); entries := 10; abstract := TRUE;
  Default(0, "   Author:", "%A"); Default(1, "    Title:", "%T");
  Default(2, "  Journal:", "%J"); Default(3, "   Volume:", "%V");
  Default(4, "    Pages:", "%P"); Default(5, "Publisher:", "%I");
  Default(6, "     City:", "%C"); Default(7, "     Date:", "%D");
  Default(8, "    Other:", "%O"); Default(9, " Keywords:", "%K");
  IF RoffArgs.count = 1 THEN
    Puts("You must specify a bibliography file (database).");
    Usage
  END;
  k := 1;
  LOOP
    IF k >= RoffArgs.count THEN EXIT END;
    a := RoffArgs.Get(k);
    IF a[0] # "-" THEN EXIT END;
    IF a[1] = "p" THEN
      IF k >= RoffArgs.count - 2 THEN
        Puts("Not enough arguments for -p option."); Usage
      END;
      INC(k); ReadSkeleton(RoffArgs.Get(k))
    ELSIF a[1] = "a" THEN
      IF k >= RoffArgs.count - 1 THEN
        Puts("No bibliofile specified after -a."); Usage
      END;
      abstract := FALSE
    ELSE
      RoffOut.String("Invalid command line flag: "); Puts(a^);
      Usage
    END;
    INC(k)
  END;
  IF k < RoffArgs.count - 1 THEN
    Puts("Too many arguments with no options."); Usage
  END;
  db := RoffArgs.Get(k);
  IF ~UnixFiles.OpenWrite(db^, {UnixFiles.create, UnixFiles.append}, Mode, fd, err) THEN
    Perror(err, db^);
    RoffDiag.Exit(1)
  END;
  failed := FALSE;
  in := RoffInput.OpenStdin("standard input"); line := NIL;
  AddBib;
  UnixFiles.Close(fd);
  RoffDiag.Exit(0)
END addbib.
