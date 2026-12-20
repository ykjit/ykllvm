; RUN: llc -mtriple=x86_64-- --yk-stackmap-add-locs --x86-asm-syntax=intel < %s | FileCheck %s

; The X86FixupBWInsts pass widens an 8/16-bit stack reload into a
; zero-extending load.
;
; This test validates that the stackmap still tracks the spill slot of a
; value reloaded this way.

; CHECK: mov word ptr [rbp - 42], ax # 2-byte Spill
; CHECK: movzx eax, word ptr [rbp - 42] # 2-byte Reload

; CHECK-LABEL: __LLVM_StackMaps:
; CHECK:      .long .Ltmp{{[0-9]+}}-f
; CHECK-NEXT: .short 0
; CHECK-NEXT: .short 1
; CHECK-NEXT: .byte 1
; CHECK-NEXT: .byte 1
; CHECK-NEXT: .byte 0
; CHECK-NEXT: .short 2
; CHECK-NEXT: .short 0
; CHECK-NEXT: .short 0
; CHECK-NEXT: .short 1
; CHECK-NEXT: .short -42

declare void @llvm.experimental.stackmap(i64, i32, ...)
declare preserve_nonecc void @g()

define i16 @f(ptr %p) {
  %x = load volatile i16, ptr %p
  ; `preserve_none` clobbers every register, forcing `%x` onto the stack.
  call preserve_nonecc void @g()
  call void (i64, i32, ...) @llvm.experimental.stackmap(i64 1, i32 0, i16 %x)
  ret i16 %x
}
