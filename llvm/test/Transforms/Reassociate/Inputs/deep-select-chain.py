import sys


def main():
    depth = int(sys.argv[1])
    assert depth > 0

    print("define i32 @deep_select_chain(i1 %p, i32 %a, i32 %b) {")
    print("entry:")
    print("  %s0 = select i1 %p, i32 %a, i32 %b")
    for i in range(1, depth):
        print(f"  %s{i} = select i1 %p, i32 %s{i - 1}, i32 %b")
    print(f"  %r = add i32 %s{depth - 1}, %a")
    print("  ret i32 %r")
    print("}")


if __name__ == "__main__":
    main()
