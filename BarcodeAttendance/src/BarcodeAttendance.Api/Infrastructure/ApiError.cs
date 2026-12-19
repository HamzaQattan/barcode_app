using BarcodeAttendance.Data;

namespace BarcodeAttendance.Api.Infrastructure;

/// <summary>Error body expected by the Flutter client: { "code": "...", "message": "..." }.</summary>
public sealed record ApiError(string Code, string? Message = null);

/// <summary>Throw from anywhere in a request to produce a clean JSON error with the given HTTP status.</summary>
public sealed class ApiException : Exception
{
    public ApiException(int status, string code, string? message = null) : base(message ?? code)
    {
        Status = status;
        Code = code;
    }

    public int Status { get; }
    public string Code { get; }
}

public sealed class ErrorHandlingMiddleware(RequestDelegate next, ILogger<ErrorHandlingMiddleware> logger)
{
    public async Task Invoke(HttpContext context)
    {
        try
        {
            await next(context);
        }
        catch (ApiException ex)
        {
            await Write(context, ex.Status, new ApiError(ex.Code, ex.Message));
        }
        catch (DomainException ex)
        {
            await Write(context, ex.Status, new ApiError(ex.Code, ex.Message));
        }
        catch (OperationCanceledException) when (context.RequestAborted.IsCancellationRequested)
        {
            // client went away; nothing to send
        }
        catch (Exception ex)
        {
            logger.LogError(ex, "Unhandled exception for {Method} {Path}", context.Request.Method, context.Request.Path);
            await Write(context, StatusCodes.Status500InternalServerError, new ApiError("SERVER_ERROR"));
        }
    }

    private static Task Write(HttpContext context, int status, ApiError body)
    {
        if (context.Response.HasStarted) return Task.CompletedTask;
        context.Response.Clear();
        context.Response.StatusCode = status;
        return context.Response.WriteAsJsonAsync(body);
    }
}
