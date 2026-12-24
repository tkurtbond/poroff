MODULE TroffStreams;
(*
 * CDDL HEADER START
 *
 * The contents of this file are subject to the terms of the
 * Common Development and Distribution License, Version 1.0 only
 * (the "License").  You may not use this file except in compliance
 * with the License.
 *
 * You can obtain a copy of the license at usr/src/OPENSOLARIS.LICENSE
 * or http://www.opensolaris.org/os/licensing.
 * See the License for the specific language governing permissions
 * and limitations under the License.
 *
 * When distributing Covered Code, include this CDDL HEADER in each
 * file and include the License file at usr/src/OPENSOLARIS.LICENSE.
 * If applicable, add the following below this CDDL HEADER, with the
 * fields enclosed by brackets "[]" replaced with your own identifying
 * information: Portions Copyright [yyyy] [name of copyright owner]
 *
 * CDDL HEADER END
 *)
(*
 * Copyright 2003 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n5.c	1.10	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n5.c	1.130 (gritter) 10/23/09
 *)
(*
 * Changes Copyright (c) 2014, 2015 Carsten Kunze <carsten.kunze at arcor.de>
 *)
(*
 * Portions Copyright (c) 2017 Roy Fisher
 *)
(*
 * University Copyright- Copyright (c) 1982, 1986, 1988
 * The Regents of the University of California
 * All Rights Reserved
 *
 * University Acknowledgment- Portions of this document are derived from
 * software developed by the University of California, Berkeley, and its
 * contributors.
 *)
(*
 * Copyright 2004 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n1.c	1.25	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n1.c	1.144 (gritter) 8/19/08
 *)
(*
 * Changes Copyright (c) 2014 Carsten Kunze <carsten.kunze at arcor.de>
 *)

(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* TroffStreams: troff's messages and streams. From n5.c: tmtmcwr
   (Tm), casetm, casetmc, caseerrprint, caseab, open1, caseopen,
   caseopena, getstream, write1, casewrite, casewritec, casewritem,
   caseclose and caserd; from n1.c: casesy; from n3.c: casepm, which
   is TroffMacros.Pm. CDDL, as they are.

   .tm and its kin write a line read in copy mode, its characters
   that aren't plain written back as the escapes that make them, at
   most Ntm - 5 - MbCurMax bytes of it: the main loop's flushi drops
   the rest of a longer line, as the C's does.

   A stream is a name and a file. The C leaves a stream whose file
   can't be opened with the descriptor -1, which its writes fail on;
   poroff's writes skip it. .close closes the file, which the C
   leaves open.

   .rd's input is TroffInput's (PushTty and rdtty). .sy runs its line
   through "sh -c", as system does, and waits for it. *)

IMPORT RoffDiag, UnixFiles, UnixErrors, UnixProcesses, UnixTerminals,
  C := TroffChars, I := TroffInput, Ma := TroffMacros, Msg := TroffMsg;

CONST
  Nl = 10;
  Ntm = 4096;  (* NTM: a message's buffer *)
  MbCurMax = 6;  (* glibc's MB_CUR_MAX in a UTF-8 locale *)
  Shell = "sh";
  Mode = 1B6H;  (* 0666, less the umask *)

TYPE
  Hook* = PROCEDURE;
  Stream = POINTER TO StreamDesc;
  StreamDesc = RECORD
    name: ARRAY 256 OF CHAR;  (* NS *)
    fd: LONGINT;  (* -1 if it couldn't be opened *)
    next: Stream
  END;

VAR
  streams: Stream;  (* in the order they were opened *)
  (* the layers above *)
  flusho*: Hook;  (* the output written out, before a message *)
  dropOutput*: Hook;  (* .ab's: the output not yet written dropped
    (obufp = obuf) *)

(* Writes buf[0..n-1] to fd *)
PROCEDURE WriteFd(fd: LONGINT; VAR buf: ARRAY OF CHAR; n: INTEGER);
VAR pos, k: LONGINT; err: UnixErrors.Error;
BEGIN
  pos := 0;
  WHILE (pos < n) & UnixFiles.Write(fd, buf, pos, n - pos, k, err) & (k > 0)
  DO INC(pos, k)
  END
END WriteFd;

(* tmtmcwr: a line read in copy mode (or each line of the macro its
   name names, if fromMacro), written to standard error (fd -1, or as
   errprint does if ep) or to fd; with ab, the output not yet written
   dropped, and nothing written if the line is empty; with tmc, less
   its last character, its newline *)
PROCEDURE Tm(ab, tmc, ep: BOOLEAN; fd: LONGINT; fromMacro: BOOLEAN);
VAR c: C.Tchar; j, n, discard, pos: INTEGER; p: Ma.Macro;
  ended, bare: BOOLEAN;
  buf: ARRAY Ntm OF CHAR; tmtab: ARRAY 33 OF CHAR;

  PROCEDURE Put(c: INTEGER);
  BEGIN
    buf[n] := CHR(c MOD 100H); INC(n)
  END Put;

  (* c, a character not a newline, into buf: tmtmcwr's label c *)
  PROCEDURE Char(c: C.Tchar);
  VAR j: INTEGER; done: BOOLEAN;
  BEGIN
    done := FALSE;
    REPEAT
      j := C.Cbits(c);
      IF C.IsCopy(c) & Ma.PutUtf8(j, buf, n) THEN done := TRUE
      ELSIF I.xflag = 0 THEN Put(SHORT(c MOD 100H)); done := TRUE
      ELSIF C.IsMot(c) THEN done := TRUE
      ELSE
        Put(ORD("\"));
        IF c = C.With(C.Ohc, C.BlBit) THEN j := ORD(":")
        ELSIF C.IsTrans(c) THEN j := ORD(")")
        ELSIF (j >= 0) & (j < 33) & (tmtab[j] # 0X) THEN j := ORD(tmtab[j])
        ELSIF j = Ma.acute THEN j := ORD("'")
        ELSIF j = Ma.grave THEN j := ORD("`")
        ELSIF j = Ma.under THEN j := ORD("_")
        ELSIF j = Ma.minus THEN j := ORD("-")
        ELSE
          DEC(n);
          IF c = C.WordSp THEN j := ORD(" ")
          ELSIF j = C.WordSp THEN j := -1
          ELSIF j = C.Flss THEN INC(discard); j := -1
          END
        END;
        IF j = C.XFunc THEN
          (* a CHAR's text, done again; other functions dropped *)
          IF C.IsXFunc(c, C.Char) & (Ma.charOut # NIL) THEN
            c := Ma.charOut(C.Sbits(c))
          ELSE done := TRUE
          END
        ELSE
          IF j >= 0 THEN Put(j) END;
          done := TRUE
        END
      END
    UNTIL done
  END Char;

BEGIN
  (* the escape that gives each control character *)
  FOR j := 0 TO 32 DO tmtab[j] := 0X END;
  tmtab[0] := "a"; tmtab[C.Left] := "{"; tmtab[C.Right] := "}";
  tmtab[C.Filler] := "&"; tmtab[C.Ohc] := "%"; tmtab[C.Cont] := "c";
  tmtab[C.Presc] := "e"; tmtab[C.Unpad] := " "; tmtab[C.XPar] := "!";
  tmtab[C.Stretch] := "~";
  INC(I.lgf);
  pos := 0; p := NIL; bare := FALSE;
  IF fromMacro THEN
    (* the C leaves lgf raised on these returns *)
    IF I.Skip(TRUE) THEN RETURN END;
    j := I.Getrq({});
    IF j = 0 THEN RETURN END;
    p := Ma.FindMn(j);
    IF (p = NIL) OR (p.body = NIL) THEN Ma.NoSuch(j); RETURN END;
    INC(I.copyf)
  ELSE
    INC(I.copyf);
    (* a bare .ab writes nothing (#1b, as groff), where the C wrote
       "User Abort" and an empty line *)
    bare := I.Skip(FALSE) & ab
  END;
  discard := 0;
  REPEAT
    n := 0; ended := FALSE;
    WHILE ~ended & (n < Ntm - 5 - MbCurMax) DO
      IF fromMacro THEN
        c := p.body.c[pos];
        IF c # 0 THEN INC(pos) ELSE fromMacro := FALSE; ended := TRUE END
      ELSE c := I.Getch()
      END;
      IF ended THEN
      ELSIF discard > 0 THEN DEC(discard)
      ELSIF c = Nl THEN Put(Nl); ended := TRUE
      ELSE Char(c)
      END
    END;
    IF I.abandoned THEN RETURN END;
    (* the C's i == NTM-2 adding a newline can't happen: n is at most
       Ntm - 6 - MbCurMax + MbCurMax *)
    IF tmc & (n > 0) THEN DEC(n) END;
    buf[n] := 0X;
    IF ab & (dropOutput # NIL) THEN dropOutput END;
    IF bare THEN
    ELSIF ep THEN
      IF flusho # NIL THEN flusho END;
      Msg.Error(buf)
    ELSIF fd < 0 THEN
      IF flusho # NIL THEN flusho END;
      (* fprintf's %s: up to a 0 *)
      RoffDiag.Start; RoffDiag.String(buf); RoffDiag.End
    ELSIF n > 0 THEN WriteFd(fd, buf, n)
    END
  UNTIL ~fromMacro;
  DEC(I.copyf); DEC(I.lgf)
END Tm;

(* .tm *)
PROCEDURE CaseTm*;
BEGIN
  Tm(FALSE, FALSE, FALSE, -1, FALSE)
END CaseTm;

(* .tmc *)
PROCEDURE CaseTmc*;
BEGIN
  Tm(FALSE, TRUE, FALSE, -1, FALSE)
END CaseTmc;

(* .errprint *)
PROCEDURE CaseErrprint*;
BEGIN
  Tm(FALSE, TRUE, TRUE, -1, FALSE)
END CaseErrprint;

(* .ab: .tm's, with the output not yet written dropped, then the exit,
   with status 1 (#1b, as groff; the C's done3(0) gave 0) *)
PROCEDURE CaseAb*;
BEGIN
  Tm(TRUE, FALSE, FALSE, -1, FALSE);
  I.Exit(1)
END CaseAb;

(* The streams *)

(* open1: .open stream file, or .opena with append *)
PROCEDURE Open(append: BOOLEAN);
VAR s, q: Stream; how: SET; err: UnixErrors.Error;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) OR (I.Getname() = 0X) OR I.Skip(TRUE) THEN RETURN END;
  NEW(s); COPY(I.nextf^, s.name); s.fd := -1; s.next := NIL;
  IF streams = NIL THEN streams := s
  ELSE q := streams; WHILE q.next # NIL DO q := q.next END; q.next := s
  END;
  IF I.Getname() = 0X THEN END;
  IF append THEN how := {UnixFiles.create, UnixFiles.append}
  ELSE how := {UnixFiles.create, UnixFiles.truncate}
  END;
  IF ~UnixFiles.OpenWrite(I.nextf^, how, Mode, s.fd, err) THEN
    s.fd := -1;
    Msg.Begin; RoffDiag.String("can't open file "); RoffDiag.String(I.nextf^);
    Msg.End;
    I.EndInput(2)
  END
END Open;

PROCEDURE CaseOpen*;
BEGIN
  Open(FALSE)
END CaseOpen;

PROCEDURE CaseOpena*;
BEGIN
  Open(TRUE)
END CaseOpena;

(* getstream: the first stream called name, or NIL, told of *)
PROCEDURE Find(name: ARRAY OF CHAR): Stream;
VAR s: Stream;
BEGIN
  s := streams;
  WHILE (s # NIL) & (s.name # name) DO s := s.next END;
  IF s = NIL THEN
    Msg.Begin; RoffDiag.String("no such stream "); RoffDiag.String(name);
    Msg.End
  END;
  RETURN s
END Find;

(* write1 *)
PROCEDURE Write(writec, writem: BOOLEAN);
VAR s: Stream;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) OR (I.Getname() = 0X) THEN RETURN END;
  s := Find(I.nextf^);
  IF s # NIL THEN Tm(FALSE, writec, FALSE, s.fd, writem) END
END Write;

PROCEDURE CaseWrite*;
BEGIN
  Write(FALSE, FALSE)
END CaseWrite;

PROCEDURE CaseWritec*;
BEGIN
  Write(TRUE, FALSE)
END CaseWritec;

PROCEDURE CaseWritem*;
BEGIN
  Write(FALSE, TRUE)
END CaseWritem;

(* .close *)
PROCEDURE CaseClose*;
VAR s, q: Stream;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) OR (I.Getname() = 0X) THEN RETURN END;
  s := Find(I.nextf^);
  IF s # NIL THEN
    IF s = streams THEN streams := s.next
    ELSE q := streams; WHILE q.next # s DO q := q.next END; q.next := s.next
    END;
    IF s.fd >= 0 THEN UnixFiles.Close(s.fd) END
  END
END CaseClose;

(* .rd [prompt]: standard input read as a macro's text, its arguments
   the rest of the line, after the prompt (or a bell) if standard
   input is a terminal (iflg 0). Under nroff's -q, the bell alone,
   the output written out first and the terminal's echo turned off
   until the input's end. *)
PROCEDURE CaseRd*;
BEGIN
  INC(I.lgf);
  IF I.Skip(FALSE) THEN END;
  IF I.Getname() = 0X THEN END;
  IF UnixTerminals.IsTerminal(0) THEN
    IF I.quiet THEN
      IF I.echo # NIL THEN I.echo(FALSE) END;
      IF flusho # NIL THEN flusho END
    END;
    RoffDiag.Start;
    IF (I.nextf[0] # 0X) & ~I.quiet THEN RoffDiag.String(I.nextf^); RoffDiag.Char(":")
    ELSE RoffDiag.Char(7X)
    END;
    RoffDiag.End
  END;
  IF I.collect # NIL THEN I.collect END;
  IF I.abandoned THEN RETURN END;
  INC(I.tty);
  I.PushTty(C.Pair(ORD("r"), ORD("d")))
END CaseRd;

(* .sy command: the rest of the line, in UTF-8 (#5b, as groff; the C
   took each character's low byte), run by sh -c. Ntm - 2 bytes are
   read at most, as the C reads; a character begun before then is
   written whole. *)
PROCEDURE CaseSy*;
VAR k: INTEGER; i: C.Tchar; c: INTEGER; buf: ARRAY Ntm + MbCurMax OF CHAR;
  cmd: UnixProcesses.Command; pr: UnixProcesses.Process;
  err: UnixErrors.Error;
BEGIN
  INC(I.lgf); INC(I.copyf);
  IF I.Skip(TRUE) THEN END;
  k := 0;
  LOOP
    IF k >= Ntm - 2 THEN EXIT END;
    i := I.Getch();
    IF I.abandoned THEN RETURN END;
    c := C.Cbits(i);
    IF c = Nl THEN EXIT END;
    IF ~(C.IsCopy(i) & (c >= 80H) & Ma.PutUtf8(c, buf, k)) THEN
      buf[k] := CHR(c MOD 100H); INC(k)
    END
  END;
  buf[k] := 0X;
  cmd := UnixProcesses.NewCommand(Shell);
  UnixProcesses.Add(cmd, "-c"); UnixProcesses.Add(cmd, buf);
  IF UnixProcesses.Start(cmd, pr, err) & UnixProcesses.Wait(pr, err) THEN END;
  DEC(I.copyf); DEC(I.lgf)
END CaseSy;

(* .pm [t]: the macros, or only their total with an argument *)
PROCEDURE CasePm*;
BEGIN
  Ma.Pm(~I.Skip(FALSE))
END CasePm;

BEGIN
  streams := NIL; flusho := NIL; dropOutput := NIL
END TroffStreams.
