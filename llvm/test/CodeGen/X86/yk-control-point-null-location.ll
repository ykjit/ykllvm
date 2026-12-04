; RUN: llc -mtriple=x86_64-unknown-linux-gnu -yk-controlpoint-null-opt -filetype=obj < %s -o %t
; RUN: llvm-objdump -dr %t | FileCheck %s --check-prefixes=CHECK,PLAIN
; RUN: llc -mtriple=x86_64-unknown-linux-gnu -yk-controlpoint-null-opt -yk-patchpoint-direct-functions-call -mc-relax-all -filetype=obj < %s -o %t
; RUN: llvm-objdump -dr %t | FileCheck %s --check-prefixes=CHECK,GOT
; RUN: llc -mtriple=x86_64-unknown-linux-gnux32 -yk-controlpoint-null-opt -yk-patchpoint-direct-functions-call < %s | FileCheck %s --check-prefix=UNGUARDED
; RUN: llc -mtriple=x86_64-unknown-linux-gnu -yk-patchpoint-direct-functions-call < %s | FileCheck %s --check-prefix=UNGUARDED

declare void @__ykrt_control_point(ptr, ptr, i64) nonlazybind
declare void @other(ptr, ptr, i64) nonlazybind
declare void @llvm.experimental.patchpoint.void(i64, i32, ptr, i32, ...)

define void @control_point(ptr %mt, ptr %location) {
; The null check, control point call, and padding must occupy exactly 13 bytes.
; CHECK-LABEL: <control_point>:
; CHECK:       [[#%x,START:]]: 48 83 3e 00 {{.*}}cmpq
; CHECK-NEXT:  74 06 {{.*}}je
; CHECK-NEXT:  ff 15 00 00 00 00 {{.*}}callq
; CHECK-NEXT:  R_X86_64_GOTPCREL{{X?}} __ykrt_control_point
; CHECK-NEXT:  90 {{.*}}nop
; CHECK-NEXT:  [[#START + 13]]:
; UNGUARDED-LABEL: control_point:
; UNGUARDED-NOT:   cmpq
; UNGUARDED:       movq __ykrt_control_point@GOTPCREL(%rip), %r11
; UNGUARDED-NEXT:  callq *%r11
  call void (i64, i32, ptr, i32, ...) @llvm.experimental.patchpoint.void(
      i64 0, i32 13, ptr @__ykrt_control_point, i32 3, ptr %mt, ptr %location, i64 0)
  ret void
}

define void @plain_patchpoint(ptr %mt, ptr %location) {
; PLAIN-LABEL: <plain_patchpoint>:
; PLAIN-NOT:   cmpq
; PLAIN:       movabsq {{.*}}, %r11
; PLAIN-NEXT:  R_X86_64_64 other
; PLAIN-NEXT:  callq *%r11
; GOT-LABEL: <plain_patchpoint>:
; GOT-NOT:   cmpq
; GOT:       movq {{.*}}(%rip), %r11
; GOT-NEXT:  R_X86_64_REX_GOTPCREL{{X?}} other
; GOT-NEXT:  callq *%r11
  call void (i64, i32, ptr, i32, ...) @llvm.experimental.patchpoint.void(
      i64 1, i32 13, ptr @other, i32 3, ptr %mt, ptr %location, i64 0)
  ret void
}
