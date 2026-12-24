import Random

struct Counting: Random.Generator {
    var next: UInt8 = 1

    mutating func fill(_ bytes: inout MutableRawSpan) throws(Random.Error) {
        for offset in bytes.byteOffsets {
            unsafe bytes.storeBytes(of: next, toUncheckedByteOffset: offset, as: UInt8.self)
            next &+= 1
        }
    }
}

struct Exhausted: Random.Generator {
    mutating func fill(_ bytes: inout MutableRawSpan) throws(Random.Error) { throw .entropyNotReady }
}
