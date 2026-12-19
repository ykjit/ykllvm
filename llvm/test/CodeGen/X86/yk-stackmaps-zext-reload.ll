; RUN: llc -mtriple=x86_64-- --yk-stackmap-add-locs < %s | FileCheck %s

; Checks that zero-extending the low byte of a register is recorded in the
; stackmap as a copy only when that register already holds a zero-extended
; 8-bit value.

declare void @llvm.experimental.patchpoint.void(i64, i32, ptr, i32, ...)
declare void @f(i8)
declare i8 @src()

; CHECK:      .long .Ltmp0-copy
; CHECK-NEXT: .short 0
; CHECK-NEXT: .short 1
; CHECK-NEXT: .byte 1
; CHECK-NEXT: .byte 1
; CHECK-NEXT: .byte 0
; CHECK-NEXT: .short 1
; It is in `rdi` (5).
; CHECK-NEXT: .short 5
; CHECK-NEXT: .short 0
; It has 1 extra location: `rdi` was zero-extended from `rbx`, which holds a
; zero-extended byte, so `rbx` is a copy.
; CHECK-NEXT: .short 1
; The extra location is `rbx` (3).
; CHECK-NEXT: .short 3
define i8 @copy(ptr %p) {
entry:
  %x = load volatile i8, ptr %p
  call void (i64, i32, ptr, i32, ...) @llvm.experimental.patchpoint.void(i64 1, i32 13, ptr @f, i32 1, i8 %x, i8 %x)
  br label %next
next:
  ret i8 %x
}

; CHECK:      .long .Ltmp1-not_copy
; CHECK-NEXT: .short 0
; CHECK-NEXT: .short 1
; CHECK-NEXT: .byte 1
; CHECK-NEXT: .byte 1
; CHECK-NEXT: .byte 0
; The value is 1 byte.
; CHECK-NEXT: .short 1
; It is in `rdi` (5).
; CHECK-NEXT: .short 5
; CHECK-NEXT: .short 0
; It has 0 extra locations: `rdi` was zero-extended from a register whose
; upper bits are unknown (a call's return value).
; CHECK-NEXT: .short 0
define i8 @not_copy() {
entry:
  %x = call i8 @src()
  call void (i64, i32, ptr, i32, ...) @llvm.experimental.patchpoint.void(i64 2, i32 13, ptr @f, i32 1, i8 %x, i8 %x)
  br label %next
next:
  ret i8 %x
}
