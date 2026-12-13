MODULE TroffDev;
(* TroffDev: the output device troff formats for, abstract (PLAN.md,
   Design, "One formatter, two devices"; Phase 9.1, #1a). The C builds
   troff twice, from the same n*.c files: with troff.d's t6.c and
   t10.c for a typesetter, and with -DNROFF and nroff.d's n6.c and
   n10.c for a terminal. Here there is one formatter, and the
   procedures both pairs of files define, which the shared code calls,
   are the methods of a Device: the typesetter's (TroffTypeset) or the
   terminal's. Where the shared C tests NROFF, the shared code tests
   dev.terminal.

   The requests and escapes of each device (.ps, .ft, \s, \f, ...)
   are not methods: each device's modules register them when it is
   set up, in the request table and in TroffEscapes' hooks.

   Not to be confused with TroffDevice, the requests and escapes that
   talk to the device (\X, \A, .papersize, ...), nor with RoffDev,
   which reads a typesetter's DESC and fonts.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT C := TroffChars;

TYPE
  Tchar = C.Tchar;

  Device* = POINTER TO DeviceDesc;
  DeviceDesc* = RECORD
    terminal*: BOOLEAN;  (* nroff's device: the C's NROFF *)
    (* a terminal's finest motion across, and its spacing for
       adjusting: the table's Hor and Adj; 0 on the typesetter *)
    hor*, adj*: INTEGER;
    (* a terminal's lines are drawn in ASCII (lp, the C's tlp) or in
       Unicode's box drawing (utf8): \D'l' and .PS's corners *)
    lp*, utf8*: BOOLEAN
  END;

VAR
  dev*: Device;  (* the device being formatted for; NIL until set *)

(* Each method halts (106) unless the device defines it. *)

(* width: c's width in basic units, as it would be set now *)
PROCEDURE (d: Device) Width*(c: Tchar): INTEGER;
BEGIN HALT(106); RETURN 0
END Width;

(* kernadjust: the kern between c and the e that follows it *)
PROCEDURE (d: Device) KernAdjust*(c, e: Tchar): INTEGER;
BEGIN HALT(106); RETURN 0
END KernAdjust;

(* mchbits: the environment's character bits and space widths, from
   its font and size *)
PROCEDURE (d: Device) Mchbits*;
BEGIN HALT(106)
END Mchbits;

(* findft: the position font i is mounted at, or -1 (with a message
   if required) *)
PROCEDURE (d: Device) FindFt*(i: INTEGER; required: BOOLEAN): INTEGER;
BEGIN HALT(106); RETURN 0
END FindFt;

(* tr2un: the Unicode code of character i in font f, or -1 *)
PROCEDURE (d: Device) Tr2un*(i, f: INTEGER): INTEGER;
BEGIN HALT(106); RETURN 0
END Tr2un;

(* the character .char \[name] defines: troff's ps2cc, a code for
   name kept for the run, or nroff's findch, else addch, the table's
   name or a new one (n1.c's casechar) *)
PROCEDURE (d: Device) CharCode*(name-: ARRAY OF CHAR): INTEGER;
BEGIN HALT(106); RETURN 0
END CharCode;

(* ptout: put out the character c, which ends an output line if it is
   a newline *)
PROCEDURE (d: Device) Ptout*(c: Tchar);
BEGIN HALT(106)
END Ptout;

(* ptlead: put out the vertical motion pending *)
PROCEDURE (d: Device) Ptlead*;
BEGIN HALT(106)
END Ptlead;

(* newpage: begin page n *)
PROCEDURE (d: Device) NewPage*(n: INTEGER);
BEGIN HALT(106)
END NewPage;

(* pttrailer: end the output *)
PROCEDURE (d: Device) Pttrailer*;
BEGIN HALT(106)
END Pttrailer;

(* dostop: stop between pages for -s, with no form feed if nofeed *)
PROCEDURE (d: Device) Dostop*(nofeed: BOOLEAN);
BEGIN HALT(106)
END Dostop;

BEGIN
  dev := NIL
END TroffDev.
