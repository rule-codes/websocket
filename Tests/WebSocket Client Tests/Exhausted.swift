#if Client && !os(Windows)
    import Random

    struct Exhausted: Random.Generator {
        mutating func fill(_ bytes: inout MutableRawSpan) throws(Random.Error) { throw .entropyNotReady }
    }
#endif
