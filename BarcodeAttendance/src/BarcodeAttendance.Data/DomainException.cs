namespace BarcodeAttendance.Data;

/// <summary>
/// A business rule was broken. Code is a stable machine code (the API sends it to the Flutter app, the web portal
/// translates it); Status is the HTTP status the API uses for it.
/// </summary>
public sealed class DomainException : Exception
{
    public DomainException(int status, string code, string? message = null) : base(message ?? code)
    {
        Status = status;
        Code = code;
    }

    public int Status { get; }
    public string Code { get; }
}
