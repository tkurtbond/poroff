MODULE inv;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* inv: an inverted index of a bibliography, made from mkey's lines of
   keys, or added to.

   Ported from heirloom-doctools' refer/inv1.c (main) and refer/glue5.c
   (err), at 2e9b0c6, under their licence, the Regents of the
   University of California's (LICENSE.d/BERKELEY.LICENSE). Their
   header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "inv1.c	1.4	05/06/02 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   What inv does, as the C's (the index itself is RefInv's):
   - Options come first, each a word of its own: -hN (the hash table's
     size, 256), -n (a new index), -a (added to, the default), -v (the
     counts on standard output), -d (the keys kept in .id), -p (sort
     through a pipe: nothing, the sort being in the process), -i file
     and -iu file (the keys read from file, not standard input, and
     with -iu the file removed after). Others are passed over. The
     index's name comes next, "Index" if there is none: its files are
     name.ia, .ib, .ic and, with -d, .id.
   - Added to, if name.ib can be read: its lists kept, and the table's
     size the old one's; name.ic's new lines go at its end, their
     places counted from it. An .ib with no .ia is "Error: No old
     pointers", exit 1.
   - .id is written anew, its places counted from 0, even when the
     index is added to.

   What poroff does differently (PLAN.md, Phase 13.2):
   - The keys are sorted in the process, with no temporary files (#6b).
   - -i with nothing after it is "Error: -i needs a file", where the C
     opens no file and says "Can't read input (null)".
   - A table's size of 0 or less (-h0, or an old index's) is "Error:
     Bad hash table size N", exit 1, where the C divides by 0.
   - A file of the index that can't be written is "Error: Can't write
     X", exit 1, where the C crashes. *)

IMPORT S := RoffStrings, T := RefText, RefInv, RoffInput, RoffOut,
  RoffDiag, RoffArgs, UnixErrors, UnixFiles;

VAR
  nhash: LONGINT;
  append, chatty, keep: BOOLEAN;
  input: RoffInput.Reader;
  remove, name: S.String;
  keys, ia, ib, ic: T.Buffer;
  old: RefInv.Old;
  x: RefInv.Index;
  lp: LONGINT;

PROCEDURE Error(msg-, arg-: ARRAY OF CHAR);
BEGIN
  RoffOut.Flush;
  RoffDiag.Start; RoffDiag.String("Error: "); RoffDiag.String(msg);
  RoffDiag.String(arg); RoffDiag.Ln; RoffDiag.End;
  RoffDiag.Exit(1)
END Error;

PROCEDURE Write(ext-: ARRAY OF CHAR; b: T.Buffer; add: BOOLEAN);
  VAR path: S.String;
BEGIN
  path := S.Concat(name^, ext);
  IF ~T.WriteFile(path^, b, add) THEN Error("Can't write ", path^) END
END Write;

PROCEDURE Options(VAR k: INTEGER);
  VAR a, f: S.String; err: UnixErrors.Error;
BEGIN
  k := 1;
  LOOP
    IF k >= RoffArgs.count THEN EXIT END;
    a := RoffArgs.Get(k);
    IF a[0] # "-" THEN EXIT END;
    CASE a[1] OF
    | "h": nhash := S.Atoi(a^, 2)
    | "n": append := FALSE
    | "a": append := TRUE
    | "v": chatty := TRUE
    | "d": keep := TRUE
    | "p":
    | "i":
      INC(k);
      IF k >= RoffArgs.count THEN Error("-i needs a file", "") END;
      f := RoffArgs.Get(k);
      IF input # NIL THEN RoffInput.Close(input) END;
      IF ~RoffInput.Open(f^, input, err) THEN Error("Can't read input ", f^) END;
      IF a[2] = "u" THEN remove := f END
    ELSE
    END;
    INC(k)
  END
END Options;

PROCEDURE BadHash;
  VAR b: T.Buffer;
BEGIN
  b := T.New(); T.Int(b, nhash, 0); Error("Bad hash table size ", b.s^)
END BadHash;

VAR k: INTEGER; err: UnixErrors.Error; path: S.String;

BEGIN
  nhash := 256; append := TRUE; chatty := FALSE; keep := FALSE;
  input := NIL; remove := NIL;
  Options(k);
  IF k < RoffArgs.count THEN name := RoffArgs.Get(k) ELSE name := S.New("Index") END;
  old.nhash := 0;
  ib := T.New();
  path := S.Concat(name^, ".ib");
  IF append & T.ReadFile(path^, ib) THEN
    ia := T.New();
    path := S.Concat(name^, ".ia");
    IF ~T.ReadFile(path^, ia) THEN Error("No old pointers", "") END;
    RefInv.Recopy(ia, ib, old);
    IF old.nhash # nhash THEN
      RoffDiag.Start; RoffDiag.String("Changing hash value to old ");
      RoffDiag.Int(old.nhash); RoffDiag.Ln; RoffDiag.End
    END;
    nhash := old.nhash;
    (* .ic is added to, its new places counted from its end *)
    ic := T.New();
    path := S.Concat(name^, ".ic");
    IF T.ReadFile(path^, ic) THEN lp := ic.len ELSE lp := 0 END
  ELSE
    append := FALSE; lp := 0;
    RefInv.Recopy(T.New(), T.New(), old)	(* no old lists *)
  END;
  IF nhash <= 0 THEN BadHash END;
  IF input = NIL THEN input := RoffInput.OpenStdin("standard input") END;
  keys := T.New(); T.ReadAll(input, keys);
  RoffInput.Close(input);
  IF remove # NIL THEN
    IF UnixFiles.Remove(remove^, err) THEN END
  END;
  RefInv.Update(keys.s^, keys.len, SHORT(nhash), keep, lp, old, x);
  Write(".ic", x.ic, append);
  IF keep THEN Write(".id", x.id, FALSE) END;
  Write(".ia", x.ia, FALSE);
  Write(".ib", x.ib, FALSE);
  IF chatty THEN
    RoffOut.Int(x.keys); RoffOut.String(" key occurrences,  ");
    RoffOut.Int(x.hashes); RoffOut.String(" hashes, ");
    RoffOut.Int(x.docs); RoffOut.String(" docs"); RoffOut.Ln
  END;

  RoffDiag.Exit(0)
END inv.
