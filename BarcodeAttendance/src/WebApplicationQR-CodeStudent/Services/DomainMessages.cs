namespace WebApplicationQR_CodeStudent.Services;

/// <summary>Arabic texts for the machine codes thrown by the shared domain services.</summary>
public static class DomainMessages
{
    public static string Arabic(string code) => code switch
    {
        "LECTURE_UNAVAILABLE" => "هذه المحاضرة غير متاحة للبدء (قد تكون بدأت أو تم تخطيها، أو أن اليوم ليس يوم دوام).",
        "NO_PLANNED_LECTURE" => "لا توجد محاضرة مجدولة متبقية. استخدم «محاضرة أخرى».",
        "SESSION_NOT_FOUND" => "لم يتم العثور على المحاضرة.",
        "SESSION_ENDED" => "انتهت هذه المحاضرة نهائياً.",
        "QR_STILL_ACTIVE" => "الرمز الحالي ما يزال صالحاً.",
        "VISIT_UNAVAILABLE" => "طلب الحضور لم يعد متاحاً (تم البتّ فيه مسبقاً).",
        "SEMESTER_NOT_CONFIGURED" => "لم يضبط القسم الفصل الدراسي لهذه المادة بعد.",
        "FORBIDDEN" => "هذا الحساب غير مرتبط بمادة دراسية.",
        _ => "تعذّر تنفيذ العملية."
    };
}
