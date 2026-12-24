MODULE TroffFileReqs;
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
 * Copyright 2004 Sun Microsystems, Inc.  All rights reserved.
 * Copyright 1989 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n1.c	1.25	05/06/08 SMI"	*)
(*	from OpenSolaris "n9.c	1.11	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n1.c	1.144 (gritter) 8/19/08
 * Sccsid @(#)n9.c	1.78 (gritter) 10/23/09
 *)
(*
 * Changes Copyright (c) 2014 Carsten Kunze <carsten.kunze at arcor.de>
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
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* TroffFileReqs: the requests that read a file named in them: .cf,
   which copies it into the output, and .psbb, which reads a
   PostScript file's bounding box; and .db. From n1.c: casecf, casedb;
   from n9.c: casepsbb, getpsbb, psgetline, psskip, getcom. CDDL, as
   they are. .cf's output is TroffOut's CopyFile. *)

IMPORT UnixFiles, UnixErrors, RoffDiag, RoffReals, S := RoffStrings,
  I := TroffInput, R := TroffRegs, L := TroffLine, Dt := TroffDitOut,
  T := TroffMain, TroffMsg;

CONST
  BufSize = 512;  (* struct fg's buf *)

TYPE
  (* struct fg: the file read, a buffer at a time *)
  File = RECORD
    buf: ARRAY BufSize OF CHAR;
    bp, ep: INTEGER;  (* the next byte in buf, and the end of those read *)
    fd: LONGINT;
    eof: BOOLEAN
  END;

(* casecf: .cf file, the file's bytes copied into the output as they
   are, the line broken first; a file that can't be opened ends the
   input, as the C's done(02) *)
PROCEDURE CaseCf;
VAR fd: LONGINT; err: UnixErrors.Error; c: CHAR;
BEGIN
  I.nextf[0] := 0X;
  IF I.Skip(TRUE) THEN RETURN END;
  c := I.Getname();
  IF (c = 0X) OR ~UnixFiles.OpenRead(I.nextf^, {}, fd, err) THEN
    TroffMsg.Begin; RoffDiag.String("can't open file ");
    RoffDiag.String(I.nextf^); TroffMsg.End;
    I.EndInput(2); RETURN
  END;
  L.Tbreak;
  Dt.CopyFile(fd);
  UnixFiles.Close(fd)
END CaseCf;

(* casedb: .db, the C's debugging level, which it has only when built
   with DEBUG; the reference is not, so it does nothing *)
PROCEDURE CaseDb;
END CaseDb;

(* psskip: n bytes passed over. The C seeks past those not in the
   buffer; they are read here, which comes to the same on a file *)
PROCEDURE Skip(VAR f: File; n: LONGINT);
VAR i, m: LONGINT; err: UnixErrors.Error;
BEGIN
  IF f.eof THEN RETURN END;
  IF f.bp < f.ep THEN
    i := f.ep - f.bp;
    IF i > n THEN INC(f.bp, SHORT(n)); RETURN END;
    f.bp := 0;
    DEC(n, i)
  END;
  LOOP
    IF n > BufSize THEN m := BufSize ELSE m := n END;
    IF (n <= 0) OR ~UnixFiles.Read(f.fd, f.buf, 0, m, m, err) OR (m <= 0)
    THEN EXIT
    END;
    DEC(n, m)
  END
END Skip;

(* psgetline: the next line, with its newline, into line; its length,
   0 at the end. A carriage return ends a line too, with the newline
   after it if there is one. As in the C, a line ended by a carriage
   return at the end of the buffer has the bytes read with the
   character after it dropped when the next line is read: the buffer
   is read again over them. *)
PROCEDURE GetLine(VAR f: File; VAR line: S.String): INTEGER;
VAR i: LONGINT; n, nl: INTEGER; err: UnixErrors.Error; t: S.String;
BEGIN
  n := 0; nl := 0;
  LOOP
    IF ~f.eof & (f.bp = 0) THEN
      IF ~UnixFiles.Read(f.fd, f.buf, 0, BufSize, i, err) OR (i <= 0) THEN
        (* the C's ep, for a read that fails, is before buf
           (decision 11) *)
        f.eof := TRUE; i := 0
      END;
      f.ep := SHORT(i)
    END;
    LOOP
      IF LEN(line^) < n + 2 THEN
        NEW(t, LEN(line^) + 128); COPY(line^, t^); line := t
      END;
      IF f.bp >= f.ep THEN EXIT END;
      IF (f.buf[f.bp] = 0AX) OR (nl # 0) THEN nl := 2; EXIT END;
      IF f.buf[f.bp] = 0DX THEN nl := 1 END;
      line[n] := f.buf[f.bp]; INC(n); INC(f.bp); line[n] := 0X
    END;
    IF (f.bp < f.ep) & (f.buf[f.bp] = 0AX) THEN
      line[n] := f.buf[f.bp]; INC(n); INC(f.bp);
      EXIT
    END;
    IF (nl = 2) OR f.eof THEN EXIT END;
    f.bp := 0
  END;
  line[n] := 0X;
  RETURN n
END GetLine;

(* getcom: whether s begins with the DSC comment tp, followed by a
   blank, a line's end or nothing; k after it if so *)
PROCEDURE GetCom(s: S.String; tp: ARRAY OF CHAR; VAR k: LONGINT): BOOLEAN;
VAR n: LONGINT; c: CHAR;
BEGIN
  n := 0;
  WHILE (tp[n] # 0X) & (s[n] = tp[n]) DO INC(n) END;
  IF tp[n] # 0X THEN RETURN FALSE END;
  c := s[n];
  IF (c = " ") OR (c = 09X) OR (c = 0DX) OR (c = 0AX) OR (c = 0X) THEN
    k := n; RETURN TRUE
  END;
  RETURN FALSE
END GetCom;

(* whether s[k ..] begins with p *)
PROCEDURE At(s: S.String; k: LONGINT; p: ARRAY OF CHAR): BOOLEAN;
VAR n: LONGINT;
BEGIN
  n := 0;
  WHILE (p[n] # 0X) & (s[k + n] = p[n]) DO INC(n) END;
  RETURN p[n] = 0X
END At;

PROCEDURE Blanks(s: S.String; VAR k: LONGINT);
BEGIN
  WHILE (s[k] = " ") OR (s[k] = 09X) DO INC(k) END
END Blanks;

(* A message about the file name *)
PROCEDURE Error(a: ARRAY OF CHAR; name: S.String; b: ARRAY OF CHAR);
BEGIN
  TroffMsg.Begin; RoffDiag.String(a); RoffDiag.String(name^);
  RoffDiag.String(b); TroffMsg.End
END Error;

(* "missing arguments" to a bounding box comment, in the C's words,
   with the newline it ends them with before errprint's *)
PROCEDURE Missing(what: ARRAY OF CHAR; name: S.String; lineno: INTEGER);
BEGIN
  TroffMsg.Begin; RoffDiag.String("missing arguments to ");
  RoffDiag.String(what); RoffDiag.String(" in "); RoffDiag.String(name^);
  RoffDiag.String(", line "); RoffDiag.Int(lineno); RoffDiag.Char(0AX);
  TroffMsg.End
END Missing;

(* The four numbers of a bounding box comment at line[k ..], into bb,
   as far as there are any; TRUE if the fourth was read *)
PROCEDURE Box(line: S.String; k: LONGINT; VAR bb: ARRAY OF LONGREAL): BOOLEAN;
VAR j: INTEGER;
BEGIN
  bb[0] := RoffReals.Strtod(line^, k);
  j := 1;
  WHILE (j < 4) & (line[k] # 0X) DO
    bb[j] := RoffReals.Strtod(line^, k); INC(j)
  END;
  RETURN j = 4
END Box;

(* getpsbb: the bounding box of the PostScript file name, into bb:
   its %%BoundingBox, or its %%HiResBoundingBox, which ends the
   search; one (atend) is looked for in the trailer, passing over the
   documents, binary and data inside the file *)
PROCEDURE GetPsbb(name: S.String; VAR bb: ARRAY OF LONGREAL);
VAR f: File; line: S.String; err: UnixErrors.Error; k: LONGINT;
  n, lineno, atend, state, indoc, m: INTEGER; found: BOOLEAN;

  (* the C's eof: TRUE if the search ends *)
  PROCEDURE Eof(): BOOLEAN;
  BEGIN
    IF ~found & ((atend = 0) OR (n = 0)) THEN
      Error("", name, " lacks a %%BoundingBox: DSC comment")
    END;
    IF (atend = 0) OR (n = 0) THEN RETURN TRUE END;
    state := 1;
    RETURN FALSE
  END Eof;

BEGIN
  IF ~UnixFiles.OpenRead(name^, {}, f.fd, err) THEN
    Error("can't open ", name, ""); RETURN
  END;
  f.bp := 0; f.ep := 0; f.eof := FALSE;
  NEW(line, 128); line[0] := 0X;
  lineno := 0; found := FALSE; atend := 0; state := 0; indoc := 0;
  LOOP
    n := GetLine(f, line);
    INC(lineno);
    IF (lineno = 1) & ((n = 0) OR ~At(line, 0, "%!PS-")) THEN
      Error("", name, " is not a DSC-conforming PostScript document");
      EXIT
    END;
    IF (n > 0) & (state # 1) & GetCom(line, "%%BoundingBox:", k) THEN
      Blanks(line, k);
      IF At(line, k, "(atend)") THEN INC(atend)
      ELSIF Box(line, k, bb) THEN found := TRUE
      ELSE Missing("%%BoundingBox:", name, lineno)
      END
    ELSIF (n > 0) & (state # 1)
        & GetCom(line, "%%HiResBoundingBox:", k) THEN
      Blanks(line, k);
      IF At(line, k, "(atend)") THEN INC(atend)
      ELSIF Box(line, k, bb) THEN EXIT
      ELSE Missing("%%HiResBoundingBox:", name, lineno)
      END
    ELSIF (n = 0) OR (state = 0) & (GetCom(line, "%%EndComments", k)
        OR (line[0] # "%") OR (line[1] = " ") OR (line[1] = 09X)
        OR (line[1] = 0DX) OR (line[1] = 0AX)) THEN
      IF Eof() THEN EXIT END
    ELSIF (indoc = 0) & GetCom(line, "%%EOF", k) THEN
      n := 0;
      IF Eof() THEN EXIT END
    ELSIF (state = 1) & (indoc = 0) & GetCom(line, "%%Trailer", k) THEN
      state := 2
    ELSIF (state = 1) & GetCom(line, "%%BeginDocument:", k) THEN
      INC(indoc)
    ELSIF (state = 1) & (indoc > 0) & GetCom(line, "%%EndDocument", k) THEN
      DEC(indoc)
    ELSIF (state = 1) & GetCom(line, "%%BeginBinary:", k) THEN
      m := S.Strtol(line^, k);
      IF m > 0 THEN Skip(f, m) END
    ELSIF (state = 1) & GetCom(line, "%%BeginData:", k) THEN
      m := S.Strtol(line^, k);
      IF m > 0 THEN
        Blanks(line, k);
        WHILE (line[k] # 0X) & (line[k] # " ") & (line[k] # 09X) DO
          INC(k)
        END;
        Blanks(line, k);
        IF At(line, k, "Bytes") THEN Skip(f, m)
        ELSIF At(line, k, "Lines") THEN
          WHILE m > 0 DO
            DEC(m);
            n := GetLine(f, line);
            IF n = 0 THEN m := -1 END
          END;
          IF (m < 0) & Eof() THEN EXIT END
        END
      END
    END
  END;
  UnixFiles.Close(f.fd)
END GetPsbb;

(* casepsbb: .psbb file, the file's bounding box in the registers llx,
   lly, urx and ury, all 0 if it has none. The name runs to the end of
   the line, blanks and all. The C leaves lgf one up, as here; the
   main loop sets it to 0 at the next line. *)
PROCEDURE CasePsbb;
VAR name, t: S.String; c, n: INTEGER; bb: ARRAY 4 OF LONGREAL; b: BOOLEAN;
BEGIN
  INC(I.lgf);
  b := I.Skip(TRUE);
  NEW(name, 14); n := 0;
  REPEAT
    c := I.Getach();
    IF n + 1 >= LEN(name^) THEN
      NEW(t, LEN(name^) + 14); COPY(name^, t^); name := t
    END;
    name[n] := CHR(c); INC(n)
  UNTIL c = 0;
  bb[0] := 0; bb[1] := 0; bb[2] := 0; bb[3] := 0;
  GetPsbb(name, bb);
  R.SetNrF("llx", SHORT(bb[0]), 0); R.SetNrF("lly", SHORT(bb[1]), 0);
  R.SetNrF("urx", SHORT(bb[2]), 0); R.SetNrF("ury", SHORT(bb[3]), 0)
END CasePsbb;

PROCEDURE Init*;
BEGIN
  T.Set("cf", CaseCf); T.Set("psbb", CasePsbb); T.Set("db", CaseDb)
END Init;

END TroffFileReqs.
