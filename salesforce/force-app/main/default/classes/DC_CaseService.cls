/** Connects the agent to Service Cloud: cases, response clocks, work orders and appointments. There is no trigger on Case, so other cases in the org are never touched. */
public with sharing class DC_CaseService {
    public class Report { @InvocableVariable(required=true) public Id contactId; @InvocableVariable(required=true) public Id assetId; @InvocableVariable(required=true) public String message; }

    @InvocableMethod(label='DriveCue: report a car problem' description='Opens a case and lets the AI agent plan who to reach, when and how')
    public static List<Id> report(List<Report> reports) {
        List<Case> cases = new List<Case>();
        for (Report r : reports) {
            Asset a = [SELECT AccountId FROM Asset WHERE Id = :r.assetId WITH USER_MODE]; List<Entitlement> e = [SELECT Id FROM Entitlement WHERE AccountId = :a.AccountId AND Name = 'DriveCue car care plan' LIMIT 1];
            cases.add(new Case(RecordTypeId = DC_Access.caseType(), AccountId = a.AccountId, ContactId = r.contactId, AssetId = r.assetId, EntitlementId = e.isEmpty() ? null : e[0].Id, Subject = 'DriveCue: car problem', Description = r.message, Origin = 'Web', DC_Next_Step__c = 'agent is planning'));
        }
        insert as system cases; List<Id> ids = new List<Id>();
        for (Case c : cases) { ids.add(c.Id); if (!Test.isRunningTest()) System.enqueueJob(new Job(c.Id)); }
        return ids;
    }
    public class Job implements Queueable, Database.AllowsCallouts {
        Id caseId; public Job(Id i) { caseId = i; }
        public void execute(QueueableContext x) {
            try { plan(caseId, new DC_Agent(), new DC_Brief()); }
            catch (Exception e) { update as system new Case(Id = caseId, DC_Next_Step__c = 'person', DC_Reason__c = 'The AI did not answer, so a person takes over.', DC_Alert_Person__c = true); }
        }
    }
    public static DC_Agent.Situation load(Id caseId) {
        Case c = [SELECT AccountId, Account.DC_Plan__c, ContactId, AssetId, Asset.ContactId, Description FROM Case WHERE Id = :caseId];
        DC_Agent.Situation s = new DC_Agent.Situation(); s.id = caseId; s.now_utc = Datetime.now().formatGmt('yyyy-MM-dd\'T\'HH:mm:ss\'+00:00\''); s.plan = c.Account.DC_Plan__c; s.message = c.Description; s.people = new List<DC_Agent.Person>();
        for (Contact k : [SELECT FirstName, Description, DC_Role__c, DC_Age__c, DC_Ok_Calls__c, DC_Ok_Texts__c, DC_Time_Zone__c FROM Contact WHERE AccountId = :c.AccountId]) {
            DC_Agent.Person p = new DC_Agent.Person(); p.name = k.FirstName; p.role = k.DC_Role__c; p.age = (Integer) k.DC_Age__c; p.notes = k.Description; p.ok_calls = k.DC_Ok_Calls__c; p.ok_texts = k.DC_Ok_Texts__c; p.time_zone = k.DC_Time_Zone__c; s.people.add(p);
            if (k.Id == c.ContactId) s.reporter = k.FirstName; if (k.Id == c.Asset.ContactId) s.main_driver = k.FirstName;
        }
        return s;
    }
    public static DC_Agent.Result plan(Id caseId, DC_Agent agent, DC_Brief briefs) {
        DC_Agent.Situation s = load(caseId); DC_Agent.Result r = agent.run(s); Case c = new Case(Id = caseId, DC_Tier__c = r.tier, DC_Next_Step__c = r.action, DC_Reach_Who__c = r.to, DC_Place__c = r.place, DC_Alert_Person__c = r.alert_person, DC_Reason__c = (r.reason == null ? r.why : r.reason)?.left(255));
        if (r.summary != null) c.Subject = 'DriveCue: ' + r.summary.left(200);
        if (r.deadline != null) c.DC_Deadline__c = (Datetime) JSON.deserialize('"' + r.deadline + '"', Datetime.class);
        for (DC_Agent.Person p : s.people) if (p.name == r.to) c.DC_Reach_At__c = DC_Booking.local(r.at_time, p.time_zone);
        if (r.action == 'person') c.Status = 'Escalated';
        DC_Brief.Brief b = briefs.write(s, r); c.DC_AI_Next_Steps__c = b.stepsText(); c.DC_Tries__c = 0;
        c.DC_AI_Data__c = JSON.serialize(new Map<String, Object>{ 'opening' => b.opening, 'avoid' => b.avoid, 'handoff' => b.handoff, 'problem' => r.problem, 'mobilePlace' => r.place != null && r.place != 'shop' ? r.place : null, 'known' => r.first_try?.get('known'), 'free' => r.first_try?.get('free') });
        Id owner = [SELECT OwnerId FROM Case WHERE Id = :caseId].OwnerId;
        if (c.DC_Reach_At__c != null) for (DC_Agent.Person p : s.people) if (p.name == r.to) {
            Datetime free = DC_Calendar.firstFree(owner, c.DC_Reach_At__c, c.DC_Deadline__c, p.time_zone, r.first_try); if (free == null) c.DC_Alert_Person__c = true; else c.DC_Reach_At__c = free;
        }
        update as system c; DC_Calendar.put(caseId, owner); return r;
    }
    /** Saves how a call ended: a booking, a handoff to a person, or a request to stop automated calls. */
    public static Boolean finishCall(Id caseId, DC_Call call) {
        Case c = [SELECT AccountId, DC_Reach_Who__c FROM Case WHERE Id = :caseId];
        if (call.stopCalls) update as system new Contact(Id = [SELECT Id FROM Contact WHERE AccountId = :c.AccountId AND FirstName = :c.DC_Reach_Who__c LIMIT 1].Id, DC_Ok_Calls__c = false);
        if (call.way != null && call.outcome == 'booked') DC_Service.save(caseId, call.way);
        if (call.outcome == 'booked') return book(caseId, call.picked) != null;
        if (call.outcome == 'person') update as system new Case(Id = caseId, DC_Next_Step__c = 'person', Status = 'Escalated');
        return true;
    }
    static String key(String place, Id accountId, String t) { return place == 'shop' ? 'shop ' + t : 'mobile ' + t; }
    public static Set<String> taken(String place) {
        return DC_Access.taken(place == 'shop' ? 'shop' : 'mobile');
    }
    /** Books one slot. The slot key is unique, so the database itself refuses a second booking. Returns null if someone else got it first. */
    public static Id book(Id caseId, String t) {
        Case c = [SELECT AccountId, AssetId, ContactId, Subject, DC_Place__c, DC_Reach_Who__c, DC_Tier__c FROM Case WHERE Id = :caseId]; Contact k = [SELECT Id, DC_Time_Zone__c FROM Contact WHERE AccountId = :c.AccountId AND FirstName = :c.DC_Reach_Who__c LIMIT 1];
        Datetime at = DC_Booking.local(t, k.DC_Time_Zone__c); Savepoint sp = Database.setSavepoint();
        try {
            WorkOrder w = new WorkOrder(CaseId = caseId, AccountId = c.AccountId, ContactId = k.Id, AssetId = c.AssetId, Subject = c.Subject.left(255)); insert as system w;
            ServiceAppointment a = new ServiceAppointment(ParentRecordId = w.Id, ContactId = k.Id, Subject = c.DC_Place__c, Status = 'Scheduled', EarliestStartTime = at, DueDate = at.addHours(1), SchedStartTime = at, SchedEndTime = at.addHours(1), DC_Slot_Key__c = key(c.DC_Place__c, c.AccountId, t)); insert as system a;
            update as system new Case(Id = caseId, Status = 'Working', DC_Next_Step__c = 'booked');
            List<CaseMilestone> m = [SELECT Id FROM CaseMilestone WHERE CaseId = :caseId AND CompletionDate = null AND MilestoneType.Name LIKE 'DriveCue%' WITH SYSTEM_MODE]; for (CaseMilestone x : m) x.CompletionDate = Datetime.now(); update as system m;
            DC_Service.start(caseId, at); return a.Id;
        } catch (DmlException e) { Database.rollback(sp); if (e.getDmlType(0) == StatusCode.DUPLICATE_VALUE) return null; throw e; }
    }
}
