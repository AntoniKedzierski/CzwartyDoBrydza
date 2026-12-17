namespace Model.DoubleDummy.Dds;

/// <summary>A DDS call that came back with something other than success, carrying the library's own words for it.</summary>
public class DdsException : Exception {

    /// <summary>The library's return code. Negative; the meanings are listed in its <c>dll.h</c>.</summary>
    public int Code { get; }


    public DdsException(int code) : base($"DDS returned error {code}: {DdsNative.DescribeError(code)}") {
        Code = code;
    }
}
