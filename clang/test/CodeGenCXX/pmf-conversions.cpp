// RUN: %clang_cc1 -triple x86_64-linux-gnu %s -O1 -emit-llvm -o - | FileCheck %s
// RUN: %clang_cc1 -triple x86_64-linux-gnu %s -emit-llvm -o /dev/null -verify -DKNOWN_OFFSET

// Check that casting `obj->*pmf` to a function pointer, with a C-style cast or
// with `reinterpret_cast`, returns the method as a function pointer.

struct A {
  virtual int virtual_method();
};

using pf_type = int (*)(A *);

// C-style cast of a `pmf` known to be virtual: load the function from the
// vtable.
// CHECK-LABEL: @_Z13known_virtualP1A(
// CHECK:         [[FN:%.*]] = load ptr, ptr %vtable
// CHECK-NEXT:    ret ptr [[FN]]
pf_type known_virtual(A *p) {
  return (pf_type)(p->*(&A::virtual_method));
}

// CHECK-LABEL: @_Z7unknownR1AMS_FivE(
// CHECK:         [[FN:%.*]] = phi ptr
// CHECK:         call void @llvm.trap()
// CHECK:         ret ptr [[FN]]
pf_type unknown(A &r, int (A::*pmf)()) {
  return reinterpret_cast<pf_type>(r.*pmf);
}

struct B1 {
  virtual int b1();
};
struct B2 {
  virtual int b2();
};
struct C : B1, B2 {};

// A `pmf` that needs a `this` adjustment. This should trap at runtime.
// CHECK-LABEL: @_Z8adjustedP1C(
// CHECK:         call void @llvm.trap()
// CHECK-NEXT:    unreachable
int (*adjusted(C *p))(C *) {
  int (C::*pmf)() = &C::b2;
  return (int (*)(C *))(p->*pmf);
}

#ifdef KNOWN_OFFSET
int (*known_adjusted(C *p))(C *) {
  return (int (*)(C *))(p->*static_cast<int (C::*)()>(&B2::b2)); // expected-error {{only zero 'this' offset is supported for vitrual member function pointer}}
}
#endif
