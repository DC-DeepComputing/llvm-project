// X86InsertX87Wait.cpp - Strict-Fp:Insert wait instruction X87 instructions //
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file defines the pass which insert x86 wait instructions after each
// X87 instructions when strict float is enabled.
//
// The logic to insert a wait instruction after an X87 instruction is as below:
// 1. If the X87 instruction don't raise float exception nor is a load/store
//    instruction, or is a x87 control instruction, don't insert wait.
// 2. If the X87 instruction is an instruction which the following instruction
//    is an X87 exception synchronizing X87 instruction, don't insert wait.
// 3. For other situations, insert wait instruction.
//
//===----------------------------------------------------------------------===//

#include "X86.h"
#include "X86InstrInfo.h"
#include "X86Subtarget.h"
#include "llvm/CodeGen/MachineBasicBlock.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/MachineFunctionPass.h"
#include "llvm/CodeGen/MachineInstr.h"
#include "llvm/CodeGen/MachineInstrBuilder.h"
#include "llvm/CodeGen/MachineOperand.h"
#include "llvm/IR/DebugLoc.h"
#include "llvm/Support/Debug.h"

using namespace llvm;

#define DEBUG_TYPE "x86-insert-x87-wait"

namespace {

class X86InsertX87WaitLegacy : public MachineFunctionPass {
public:
  static char ID;

  X86InsertX87WaitLegacy() : MachineFunctionPass(ID) {}

  bool runOnMachineFunction(MachineFunction &MF) override;

  StringRef getPassName() const override {
    return "X86 insert wait instruction";
  }
};
} // end anonymous namespace

char X86InsertX87WaitLegacy::ID = 0;

FunctionPass *llvm::createX86InsertX87WaitLegacyPass() {
  return new X86InsertX87WaitLegacy();
}

static bool insertWaitInstruction(MachineFunction &MF) {
  if (!MF.getFunction().hasFnAttribute(Attribute::StrictFP))
    return false;

  const X86Subtarget &ST = MF.getSubtarget<X86Subtarget>();
  const X86InstrInfo *TII = ST.getInstrInfo();
  bool Changed = false;

  for (MachineBasicBlock &MBB : MF) {
    for (MachineBasicBlock::iterator MI = MBB.begin(); MI != MBB.end(); ++MI) {
      // Jump non X87 instruction.
      if (!X86::isX87Instruction(*MI))
        continue;
      // If the instruction instruction neither has float exception nor is
      // a load/store instruction, or the instruction is x87 control
      // instruction, do not insert wait.
      if (!(MI->mayRaiseFPException() || MI->mayLoadOrStore()) ||
          X86::classifyX87ControlInstruction(MI->getOpcode()) !=
              X86::X87ControlKind::NotControl)
        continue;
      // If the following instruction is an X87 instruction that performs the
      // wait operation itself, we can omit inserting wait. Skip
      // meta-instructions so the decision is independent of debug info, and
      // keep the wait for non-waiting (FN-prefixed) successors.
      MachineBasicBlock::iterator AfterMI = std::next(MI);
      MachineBasicBlock::iterator NextMI = AfterMI;
      while (NextMI != MBB.end() && NextMI->isMetaInstruction())
        ++NextMI;
      if (NextMI != MBB.end() && X86::isX87Instruction(*NextMI) &&
          X86::classifyX87ControlInstruction(NextMI->getOpcode()) !=
              X86::X87ControlKind::NonWaiting)
        continue;

      BuildMI(MBB, AfterMI, MI->getDebugLoc(), TII->get(X86::WAIT));
      LLVM_DEBUG(dbgs() << "\nInsert wait after:\t" << *MI);
      // Jump the newly inserting wait
      ++MI;
      Changed = true;
    }
  }
  return Changed;
}

bool X86InsertX87WaitLegacy::runOnMachineFunction(MachineFunction &MF) {
  return insertWaitInstruction(MF);
}

PreservedAnalyses X86InsertX87WaitPass::run(MachineFunction &MF,
                                            MachineFunctionAnalysisManager &) {
  return insertWaitInstruction(MF) ? getMachineFunctionPassPreservedAnalyses()
                                         .preserveSet<CFGAnalyses>()
                                   : PreservedAnalyses::all();
}
