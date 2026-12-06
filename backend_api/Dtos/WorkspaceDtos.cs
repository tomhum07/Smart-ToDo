namespace SmartTodo.Api.Dtos;

public record CreateWorkspaceRequest(
    string Name,
    string? Description,
    string OwnerUid,
    string OwnerName,
    string? OwnerEmail
);

public record JoinWorkspaceRequest(
    string InviteCode,
    string UserUid,
    string DisplayName,
    string? Email
);

public record UpdateWorkspaceSettingsRequest(
    string RequesterUid,
    bool AllowMembersEditTasks
);

public record DayTimeRangeDto(
    string StartTime,
    string EndTime
);

public record UpsertScheduleRequest(
    string Title,
    int DayOfWeek,
    string? ScheduleDate,
    bool IsRecurring,
    string? StartTime,
    string? EndTime,
    string? Location,
    string? Note,
    string? ColorHex,
    string? CreatedByName,
    List<int>? RepeatDays = null,
    long? DueDate = null,
    int RemindBeforeMinutes = 10,
    Dictionary<string, DayTimeRangeDto>? DayTimeRanges = null
);

public record UpsertTaskRequest(
    string? ScheduleId,
    string Title,
    string? Description,
    int Priority,
    bool IsCompleted,
    long? DueDate,
    string? AssigneeUid,
    string? AssigneeName,
    bool? AllowMembersEdit = null,
    string? RequesterUid = null
);

public record CreateNoteRequest(
    string? ScheduleDate,
    string Title,
    string? Content,
    string? ColorHex,
    string? AuthorName,
    List<string>? ImageUrls = null
);

public record WorkspaceSummaryDto(
    string Id,
    string Name,
    string Description,
    string InviteCode,
    string OwnerUid,
    string OwnerName,
    int MemberCount,
    bool AllowMembersEditTasks,
    long CreatedAt
);

public record WorkspaceMemberDto(
    string Id,
    string UserUid,
    string DisplayName,
    string Email,
    string Role,
    long JoinedAt
);

public record WorkspaceScheduleDto(
    string Id,
    string WorkspaceId,
    string Title,
    int DayOfWeek,
    string? ScheduleDate,
    bool IsRecurring,
    List<int> RepeatDays,
    string StartTime,
    string EndTime,
    Dictionary<string, DayTimeRangeDto> DayTimeRanges,
    string Location,
    string Note,
    string ColorHex,
    long? DueDate,
    int RemindBeforeMinutes,
    string CreatedByName,
    long UpdatedAt
);

public record WorkspaceTaskDto(
    string Id,
    string WorkspaceId,
    string? ScheduleId,
    string Title,
    string Description,
    int Priority,
    bool IsCompleted,
    long? DueDate,
    string? AssigneeUid,
    string? AssigneeName,
    bool AllowMembersEdit,
    long UpdatedAt
);

public record WorkspaceNoteDto(
    string Id,
    string WorkspaceId,
    string? ScheduleDate,
    string Title,
    string Content,
    string ColorHex,
    string AuthorName,
    List<string> ImageUrls,
    long UpdatedAt
);

public record WorkspaceOverviewDto(
    WorkspaceSummaryDto Workspace,
    List<WorkspaceMemberDto> Members,
    List<WorkspaceScheduleDto> Schedules,
    List<WorkspaceTaskDto> Tasks,
    List<WorkspaceNoteDto> Notes
);
