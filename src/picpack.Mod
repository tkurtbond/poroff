MODULE picpack;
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
(*
 * Copyright (c) 2001 by Sun Microsystems, Inc.
 * All rights reserved.
 *)
(*	from OpenSolaris "picpack.c	1.6	05/06/08 SMI"	 SVr4.0 1.1		*)
(*	from OpenSolaris "misc.c	1.6	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *)
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* picpack: copies troff input, putting before each input file the
   pictures its picture requests (.BP and .PI) name, in the in-line
   form that troff passes through unread and dpost takes back:

	\!x X InlinePicture <name> <size>
	\!<each line of the picture, its \s doubled>

   so that a document and its pictures go as one file.

   Ported from heirloom-doctools' picpack/picpack.c (main, options,
   newkeys, arguments, copystdin, picpack, do_inline, gotpicfile,
   addpicfile, error), at 2e9b0c6, under its licence, the CDDL
   (LICENSE.d/OPENSOLARIS.LICENSE).

   What the C does, which this keeps, including what its manual page
   doesn't say:
   - Each input file is read twice: first for its picture requests,
     each picture put out once, the first time it is named in any file,
     and then the file is copied whole. (The C reads standard input
     into a temporary file for this; this reads it into memory.) A
     second "-" finds standard input at its end.
   - A request is a line that begins with one of the keys, ".BP" and
     ".PI", or -k's list, split at blanks and commas; a key matches
     any line that begins with it (".BPX"). The picture's name is the
     line's second word, cut at a "(" (".PI p.ps(1,2)" names p.ps),
     unless the word begins with "(", when it is kept whole: the C cuts
     with strtok, which skips the "("s a word begins with, and keeps
     strtok's cut but not the start it gives (#1a, Phase 16.2).
   - A line is read as a C string, to its first NUL.
   - The picture's size is fstat's; a picture of size 0 puts out
     nothing, but counts as put out. A picture with no newline at its
     end is given one (not counted in the size).
   - A picture that can't be read is warned of ("can't read picture
     file"), unless -q, and warned of again each time it is named; the
     exit status stays 0. An input file that can't be opened ends
     picpack ("can't open"), status 1, unless -I.
   - -D (the C's debugging) does nothing. A bad option is getopt's
     message, and status 1, unless -I came before it.
   - Messages are named by the command as it was run.

   Where this differs (docs/user/differences.md):
   - A line that begins with two keys (-k ".B,.BP") is read once, by
     the first, not once for each: a picture that can't be read is
     warned of once (#2b, Phase 16.2).
   - A directory named as a picture is warned of as one that can't be
     read; the C put out its fstat size, which depends on the file
     system, and no bytes, so dpost read the document as the picture
     (#3b).
   - -k takes any number of keys; the C took 10, and more was "too
     many key strings", status 1 (#4b).
   - Under -I, an input file that can't be opened is passed over, after
     its message; the C went on reading through a null FILE and
     crashed. A picture's name may be of any length: the C's was 99
     bytes, and a longer one overran its buffer (decision 11). *)

IMPORT S := RoffStrings, RoffInput, RoffOut, RoffDiag, RoffArgs,
  Getopt := RoffGetopt, UnixFiles, UnixErrors;

CONST
  OptNames = "k:qDI";
  StdinName = "-";

TYPE
  Strings = POINTER TO ARRAY OF S.String;

VAR
  keys: Strings;  (* the request keys, keys[0 .. nkeys-1] *)
  nkeys: INTEGER;
  packed: Strings;  (* the pictures put out, packed[0 .. npacked-1] *)
  npacked: INTEGER;
  quiet: BOOLEAN;  (* -q: no "can't read picture file" *)
  ignore: BOOLEAN;  (* -I: a fatal error doesn't end picpack *)
  stdin: RoffInput.Reader;  (* the one standard input, for every "-" *)

(* a with s added at n, made larger as it needs to be *)
PROCEDURE Add(VAR a: Strings; VAR n: INTEGER; s: S.String);
  VAR b: Strings; i: INTEGER;
BEGIN
  IF n = LEN(a^) THEN
    NEW(b, 2 * LEN(a^));
    FOR i := 0 TO n - 1 DO b[i] := a[i] END;
    a := b
  END;
  a[n] := s; INC(n)
END Add;

(* Sets the keys to list's words, split at blanks and commas, as
   strtok(list, " ,") splits it: newkeys *)
PROCEDURE NewKeys(list-: ARRAY OF CHAR);
  VAR i, j, k: LONGINT; w: S.String;
BEGIN
  nkeys := 0; i := 0;
  LOOP
    WHILE (list[i] = " ") OR (list[i] = ",") DO INC(i) END;
    IF list[i] = 0X THEN EXIT END;
    j := i;
    WHILE (list[j] # 0X) & (list[j] # " ") & (list[j] # ",") DO INC(j) END;
    NEW(w, j - i + 1);
    FOR k := 0 TO j - i - 1 DO w[k] := list[i + k] END;
    w[j - i] := 0X;
    Add(keys, nkeys, w);
    i := j
  END
END NewKeys;

(* A message, "picpack: <msg><arg>" *)
PROCEDURE Message(msg-, arg-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Begin; RoffDiag.String(msg); RoffDiag.String(arg);
  RoffDiag.Ln; RoffDiag.End
END Message;

PROCEDURE Options(p: Getopt.Parser);
  VAR ch: CHAR; arg: S.String;
BEGIN
  WHILE Getopt.Next(p, ch, arg) DO
    CASE ch OF
      "k": NewKeys(arg^)
    | "q": quiet := TRUE
    | "D":
    | "I": ignore := TRUE
    | "?":
      (* getopt has said what; error(FATAL, "") says nothing more *)
      IF ~ignore THEN RoffDiag.Exit(1) END
    END
  END
END Options;

(* C's isspace, as sscanf's %s reads words *)
PROCEDURE IsSpace(ch: CHAR): BOOLEAN;
BEGIN
  RETURN (ch = " ") OR (ch >= 9X) & (ch <= 0DX)
END IsSpace;

(* Whether line, up to its first 0X, begins with key: strncmp *)
PROCEDURE BeginsWith(line-: ARRAY OF CHAR; key-: ARRAY OF CHAR): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (key[i] # 0X) & (line[i] = key[i]) DO INC(i) END;
  RETURN key[i] = 0X
END BeginsWith;

(* The picture line names, sscanf(line, "%*s %s") and strtok(name,
   "("), or NIL if it has no second word *)
PROCEDURE PictureName(line-: ARRAY OF CHAR): S.String;
  VAR i, j, k, n: LONGINT; name: S.String;
BEGIN
  i := 0;
  WHILE IsSpace(line[i]) DO INC(i) END;
  WHILE (line[i] # 0X) & ~IsSpace(line[i]) DO INC(i) END;
  WHILE IsSpace(line[i]) DO INC(i) END;
  IF line[i] = 0X THEN RETURN NIL END;
  j := i;
  WHILE (line[j] # 0X) & ~IsSpace(line[j]) DO INC(j) END;
  (* strtok skips the "("s the word begins with, and puts a 0X at the
     first "(" after them; the name kept is the whole word, so its
     first "(" that follows something else ends it *)
  k := i;
  WHILE (k < j) & (line[k] = "(") DO INC(k) END;
  IF k < j THEN
    WHILE (k < j) & (line[k] # "(") DO INC(k) END;
    j := k
  END;
  n := j - i;
  NEW(name, n + 1);
  FOR k := 0 TO n - 1 DO name[k] := line[i + k] END;
  name[n] := 0X;
  RETURN name
END PictureName;

(* Whether name was put out already: gotpicfile *)
PROCEDURE Packed(name-: ARRAY OF CHAR): BOOLEAN;
  VAR i: INTEGER;
BEGIN
  FOR i := 0 TO npacked - 1 DO
    IF S.Equal(packed[i]^, name) THEN RETURN TRUE END
  END;
  RETURN FALSE
END Packed;

(* Puts out the picture name in the in-line form: do_inline *)
PROCEDURE Inline(name: S.String);
  VAR r: RoffInput.Reader; err: UnixErrors.Error; info: UnixFiles.Info;
    buf: S.String; n, i: LONGINT; last: CHAR;
BEGIN
  IF ~RoffInput.Open(name^, r, err) OR RoffInput.IsDirectory(r) THEN
    IF r # NIL THEN RoffInput.Close(r) END;
    IF ~quiet THEN Message("can't read picture file ", name^) END
  ELSE
    IF RoffInput.FileStatus(r, info, err) & (info.size > 0) THEN
      RoffOut.String("\!x X InlinePicture "); RoffOut.String(name^);
      RoffOut.Char(" "); RoffOut.Int(info.size); RoffOut.Ln;
      (* to the end, whatever the size said, as the C reads *)
      RoffInput.ReadAll(r, buf, n);
      last := 0AX;
      FOR i := 0 TO n - 1 DO
        IF last = 0AX THEN RoffOut.String("\!") END;
        last := buf[i];
        IF last = "\" THEN RoffOut.Char("\") END;
        RoffOut.Char(last)
      END;
      IF last # 0AX THEN RoffOut.Ln END
    END;
    RoffInput.Close(r);
    Add(packed, npacked, name)
  END
END Inline;

(* The first pass over buf[0 .. n-1], an input file: the pictures its
   requests name put out, each once *)
PROCEDURE Scan(VAR buf: ARRAY OF CHAR; n: LONGINT);
  VAR i, j, len: LONGINT; k: INTEGER; line, b, name: S.String;
BEGIN
  NEW(line, 128); i := 0;
  WHILE i < n DO
    (* the line, read as a C string: what reads it stops at a 0X *)
    len := 0;
    WHILE (i < n) & (buf[i] # 0AX) DO
      IF len + 1 >= LEN(line^) THEN
        NEW(b, 2 * LEN(line^));
        FOR j := 0 TO len - 1 DO b[j] := line[j] END;
        line := b
      END;
      line[len] := buf[i]; INC(len); INC(i)
    END;
    INC(i);
    line[len] := 0X;
    k := 0;
    WHILE (k < nkeys) & ~BeginsWith(line^, keys[k]^) DO INC(k) END;
    IF k < nkeys THEN
      name := PictureName(line^);
      IF (name # NIL) & ~Packed(name^) THEN Inline(name) END
    END
  END
END Scan;

(* Both passes over the input file r: picpack *)
PROCEDURE Pack(r: RoffInput.Reader);
  VAR buf: S.String; n: LONGINT;
BEGIN
  RoffInput.ReadAll(r, buf, n);
  Scan(buf^, n);
  RoffOut.Bytes(buf^, n)
END Pack;

(* The input files, or standard input: arguments *)
PROCEDURE Arguments(p: Getopt.Parser);
  VAR i: INTEGER; a: S.String; r: RoffInput.Reader; err: UnixErrors.Error;
BEGIN
  IF p.count = 0 THEN
    Pack(stdin)
  ELSE
    FOR i := 0 TO p.count - 1 DO
      a := Getopt.Operand(p, i);
      IF S.Equal(a^, StdinName) THEN
        Pack(stdin)
      ELSIF RoffInput.Open(a^, r, err) THEN
        Pack(r); RoffInput.Close(r)
      ELSE
        Message("can't open ", a^);
        IF ~ignore THEN RoffDiag.Exit(1) END
      END
    END
  END
END Arguments;

VAR p: Getopt.Parser; name: S.String;

BEGIN
  (* messages are named by the command as it was run, path and all *)
  name := RoffArgs.Get(0); RoffDiag.SetName(name^);
  NEW(keys, 4); nkeys := 0;
  Add(keys, nkeys, S.New(".BP")); Add(keys, nkeys, S.New(".PI"));
  NEW(packed, 8); npacked := 0;
  quiet := FALSE; ignore := FALSE;
  stdin := RoffInput.OpenStdin(StdinName);
  p := Getopt.New(OptNames);
  Options(p);
  Arguments(p);
  RoffDiag.Exit(0)
END picpack.
