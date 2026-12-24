MODULE DpostRequest;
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
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "request.c	1.5	05/06/08 SMI"	 SVr4.0 1.1		*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)request.c	1.3 (gritter) 8/9/05
 *)

(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* DpostRequest: dpost's -R requests, such as manual feed, for the whole
   job or for one page. From heirloom-doctools'
   troff/troff.d/dpost.d/request.c (saverequest, writerequest,
   dumprequest); CDDL, as request.c is.

   -R's argument is "want", "want:page" or "want:page:file", its parts
   separated by runs of ":" and " " (strtok). Page 0, the default, is
   the whole job's setup; another is the page of that number in the
   output, counted from 1. The file, ps.requests in the PostScript
   directory by default, holds sections, each begun by a line "@name";
   a request writes every section whose line's name begins with want,
   less the lines in it that begin with "#" or "%".

   The C reads the file with fgets into a buffer of 100 bytes, so it
   takes each piece of a longer line for a line, one beginning with "@"
   for a section's; and it doesn't look at the line that ends a section
   to see whether it begins the next one, so of two sections in a row
   that want names, the second is lost. poroff reads lines whole, and
   looks at every "@" line (PLAN.md, Phase 6.2, chunk 1, #1b). A line
   is copied up to its first 0X byte, as fprintf's "%s" copies it.

   A want of separators only, which the C saves as a null pointer and
   then crashes on, is dropped (decision 11). *)

IMPORT UnixErrors, RoffData, RoffInput, Out := DpostOut, S := RoffStrings;

CONST
  MaxRequest = 30;  (* request.h's MAXREQUEST *)

TYPE
  Request = RECORD
    want: S.String;
    page: INTEGER;
    file: S.String
  END;

VAR
  request: ARRAY MaxRequest OF Request;
  nextreq: INTEGER;
  requestfile: S.String;

(* The next part of s at i, after separators, as strtok(s, ": ") gives
   it, or NIL if there is none *)
PROCEDURE Token(s-: ARRAY OF CHAR; VAR i: LONGINT): S.String;
  VAR j: LONGINT;
BEGIN
  WHILE (s[i] = ":") OR (s[i] = " ") DO INC(i) END;
  IF s[i] = 0X THEN RETURN NIL END;
  j := i;
  WHILE (s[i] # 0X) & (s[i] # ":") & (s[i] # " ") DO INC(i) END;
  RETURN S.Sub(s, j, i - j)
END Token;

(* saverequest: keeps the request want, or gives FALSE if there are
   MaxRequest already, for dpost to say it ignores it *)
PROCEDURE Save*(want-: ARRAY OF CHAR): BOOLEAN;
  VAR i: LONGINT; t: S.String;
BEGIN
  IF nextreq = MaxRequest THEN RETURN FALSE END;
  i := 0;
  t := Token(want, i);
  IF t # NIL THEN
    request[nextreq].want := t;
    t := Token(want, i);
    IF t = NIL THEN request[nextreq].page := 0
    ELSE request[nextreq].page := S.Atoi(t^, 0)
    END;
    t := Token(want, i);
    IF t = NIL THEN request[nextreq].file := requestfile
    ELSE request[nextreq].file := t
    END;
    INC(nextreq)
  END;
  RETURN TRUE
END Save;

(* Whether buf, at 1, begins with want, as strncmp(want, &buf[1],
   strlen(want)) finds it *)
PROCEDURE Names(want-, buf-: ARRAY OF CHAR): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (want[i] # 0X) & (want[i] = buf[i + 1]) DO INC(i) END;
  RETURN want[i] = 0X
END Names;

(* dumprequest: copies file's sections for want to out; a file that
   can't be opened is passed over without a word, as the C passes it *)
PROCEDURE Dump(want-, file-: ARRAY OF CHAR; out: Out.Stream);
  VAR r: RoffInput.Reader; err: UnixErrors.Error;
    line: S.String; n: LONGINT; copying: BOOLEAN;
BEGIN
  IF RoffInput.Open(file, r, err) THEN
    line := NIL; copying := FALSE;
    WHILE RoffInput.ReadLine(r, line, n) DO
      IF line[0] = "@" THEN copying := Names(want, line^)
      ELSIF copying & (line[0] # "#") & (line[0] # "%") THEN
        Out.String(out, line^)
      END
    END;
    RoffInput.Close(r)
  END
END Dump;

(* writerequest: writes the requests for page to out *)
PROCEDURE Write*(page: INTEGER; out: Out.Stream);
  VAR i: INTEGER;
BEGIN
  FOR i := 0 TO nextreq - 1 DO
    IF request[i].page = page THEN
      Dump(request[i].want^, request[i].file^, out)
    END
  END
END Write;

BEGIN
  nextreq := 0;
  requestfile := S.Concat(RoffData.pstDir^, "/ps.requests")
END DpostRequest.
