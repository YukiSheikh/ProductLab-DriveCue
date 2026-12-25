/** What the rep's planner screen calls. */
public with sharing class DC_Planner {
    @TestVisible static DC_Agent.Model ai = new DC_Agent.Model();
    public class Choice { @AuraEnabled public String value, label; }
    public class Row {
        @AuraEnabled public String id, caseNumber, summary, message, tier, next, who, theirTime, place, reason, opening, avoid, handoff, status, car, phoneOk, owner, ownerId, light, way, stage;
        @AuraEnabled public Datetime reachAt, deadline; @AuraEnabled public Boolean alert; @AuraEnabled public Integer tries; @AuraEnabled public List<DC_Brief.Step> steps;
    }
    @AuraEnabled public static List<Row> day() { return dayFor(false); }
    /** Reps always get their own cases. Only a manager can ask for the whole team. */
    @AuraEnabled public static List<Row> dayFor(Boolean team) {
        Id me = UserInfo.getUserId(); Boolean all = team == true && DC_Access.isManager();
        List<Row> out = new List<Row>(); Map<String, Contact> people = new Map<String, Contact>();
        Set<Id> owners = new Set<Id>{ me }; if (all) for (Choice c : reps()) owners.add(c.value);
        List<Case> cases = [SELECT Id, OwnerId, Owner.Name, CaseNumber, AccountId, Subject, Description, Status, Asset.Name, Asset.DC_Service_Due__c, Asset.DC_Miles__c, Asset.DC_Miles_Due__c, DC_Tier__c, DC_Next_Step__c, DC_Reach_Who__c, DC_Reach_At__c, DC_Deadline__c, DC_Place__c, DC_Reason__c, DC_Alert_Person__c, DC_Tries__c, DC_AI_Next_Steps__c, DC_AI_Data__c, DC_Service_Way__c, DC_Stage__c FROM Case WHERE RecordTypeId = :DC_Access.caseType() AND DC_Next_Step__c != null AND IsClosed = false AND OwnerId IN :owners ORDER BY CreatedDate DESC LIMIT 40];
        Set<Id> accounts = new Set<Id>(); for (Case c : cases) accounts.add(c.AccountId);
        for (Contact k : [SELECT FirstName, AccountId, DC_Time_Zone__c, DC_Ok_Calls__c, DC_Ok_Texts__c FROM Contact WHERE AccountId IN :accounts]) people.put(k.AccountId + k.FirstName, k);
        for (Case c : cases) {
            Row r = new Row(); r.id = c.Id; r.owner = c.Owner.Name; r.ownerId = c.OwnerId; r.caseNumber = c.CaseNumber; r.summary = c.Subject.removeStart('DriveCue: '); r.message = c.Description; r.tier = c.DC_Tier__c; r.next = c.DC_Next_Step__c; r.who = c.DC_Reach_Who__c; r.place = c.DC_Place__c; r.reason = c.DC_Reason__c; r.status = c.Status; r.car = c.Asset?.Name; r.way = c.DC_Service_Way__c; r.stage = c.DC_Stage__c; r.light = c.Asset == null ? null : DC_Home.late(c.Asset);
            r.reachAt = c.DC_Reach_At__c; r.deadline = c.DC_Deadline__c; r.alert = c.DC_Alert_Person__c; r.tries = (Integer) c.DC_Tries__c; r.steps = new List<DC_Brief.Step>(); Contact k = people.get(c.AccountId + c.DC_Reach_Who__c);
            if (k != null) { if (r.reachAt != null) r.theirTime = r.reachAt.format('EEE h:mm a', k.DC_Time_Zone__c); r.phoneOk = k.DC_Ok_Calls__c && k.DC_Ok_Texts__c ? 'calls and texts' : k.DC_Ok_Calls__c ? 'calls only' : k.DC_Ok_Texts__c ? 'texts only' : 'no automated contact'; }
            if (c.DC_AI_Data__c != null) { Map<String, Object> d = (Map<String, Object>) JSON.deserializeUntyped(c.DC_AI_Data__c); r.opening = (String) d.get('opening'); r.avoid = (String) d.get('avoid'); r.handoff = (String) d.get('handoff'); }
            if (c.DC_AI_Next_Steps__c != null) for (String line : c.DC_AI_Next_Steps__c.split('\n')) { DC_Brief.Step s = new DC_Brief.Step(); String x = line.substringAfter('. '); s.owner = x.substringBefore(': '); s.step = x.substringAfter(': ').trim(); r.steps.add(s); }
            out.add(r);
        }
        return out;
    }
    @AuraEnabled public static List<Choice> cars() {
        List<Choice> out = new List<Choice>(); for (Contact k : [SELECT Id, Name, AccountId, DC_Role__c FROM Contact WHERE Account.DC_Plan__c != null ORDER BY Account.Name, DC_Age__c DESC]) for (Asset a : [SELECT Id, Name FROM Asset WHERE AccountId = :k.AccountId]) { Choice c = new Choice(); c.value = k.Id + '|' + a.Id; c.label = k.Name + ' (' + k.DC_Role__c + ') about the ' + a.Name; out.add(c); } return out;
    }
    @AuraEnabled public static Id report(String who, String message) {
        if (String.isBlank(message)) throw problem('Write what the customer said first.'); DC_CaseService.Report r = new DC_CaseService.Report(); r.contactId = who.split('\\|')[0]; r.assetId = who.split('\\|')[1]; r.message = message.left(1000); return DC_CaseService.report(new List<DC_CaseService.Report>{ r })[0];
    }
    static AuraHandledException problem(String m) { return DC_Access.problem(m); }
    static Contact person(Case c) { return [SELECT Id, Description, DC_Time_Zone__c FROM Contact WHERE AccountId = :c.AccountId AND FirstName = :c.DC_Reach_Who__c LIMIT 1]; }
    static Case load(Id i) { DC_Access.check(i); Case c = [SELECT Id, AccountId, DC_Reach_Who__c, DC_Place__c, DC_Tier__c, DC_Next_Step__c, CreatedDate FROM Case WHERE Id = :i]; if (c.DC_Reach_Who__c == null) throw problem('This case needs a person first, so no times are offered.'); return c; }
    static List<String> open(Case c, Contact k) { return DC_Booking.openTimes(Datetime.now(), k.DC_Time_Zone__c, c.DC_Tier__c, DC_CaseService.taken(c.DC_Place__c)); }
    static Choice choice(String t) { Choice c = new Choice(); c.value = t; c.label = Datetime.valueOfGmt(t + ':00').formatGmt('EEE, MMM d, h a'); return c; }

    /** AI picks up to two open times that fit the customer's day. */
    @AuraEnabled public static List<Choice> suggest(Id caseId) {
        Case c = load(caseId); Contact k = person(c); List<Choice> out = new List<Choice>();
        try { for (String t : new DC_Booking(ai).offer(k.Description, c.DC_Place__c, open(c, k))) out.add(choice(t)); } catch (aiplatform.ModelsAPI.createGenerations_ResponseException e) { throw problem('The AI is busy. Try again in a few minutes, or pick a time yourself.'); }
        return out;
    }
    public class Heard { @AuraEnabled public String kind; @AuraEnabled public Choice picked; }
    /** AI works out what the customer meant. A request to stop calls is saved at once. */
    @AuraEnabled public static Heard customerSaid(Id caseId, String words, List<String> offered) {
        Case c = load(caseId); Contact k = person(c); DC_Booking b = new DC_Booking(ai); b.today = Datetime.now().format('EEEE yyyy-MM-dd HH:mm', k.DC_Time_Zone__c); DC_Booking.Reply r; Heard h = new Heard();
        try { r = b.understand(words.left(500), offered, open(c, k)); } catch (aiplatform.ModelsAPI.createGenerations_ResponseException e) { throw problem('The AI is busy. Try again in a few minutes, or pick a time yourself.'); }
        h.kind = r.kind; if (r.at_time != null) h.picked = choice(r.at_time); if (r.kind == 'stop') update as system new Contact(Id = k.Id, DC_Ok_Calls__c = false); return h;
    }
    @AuraEnabled public static String book(Id caseId, String t) {
        Case c = load(caseId); if (!open(c, person(c)).contains(t)) throw problem('That time is not open. Choose another one.');
        if (DC_CaseService.book(caseId, t) == null) throw problem('Someone just took that time. Choose another one.');
        delete as system [SELECT Id FROM Event WHERE WhatId = :caseId AND Subject LIKE 'DriveCue%' AND StartDateTime > :Datetime.now() WITH SYSTEM_MODE]; return 'Booked for ' + choice(t).label + '.';
    }
    public class Me { @AuraEnabled public String name; @AuraEnabled public Boolean manager; @AuraEnabled public List<Choice> reps; }
    @AuraEnabled public static Me me() { Me m = new Me(); m.name = UserInfo.getFirstName(); m.manager = DC_Access.isManager(); m.reps = m.manager ? reps() : new List<Choice>(); return m; }
    static List<Choice> reps() {
        List<Choice> out = new List<Choice>(); Set<Id> seen = new Set<Id>();
        for (PermissionSetAssignment a : [SELECT AssigneeId, Assignee.Name FROM PermissionSetAssignment WHERE PermissionSet.Name IN ('DriveCue_Rep', 'DriveCue_Manager', 'DriveCue_Demo') AND Assignee.IsActive = true WITH SYSTEM_MODE ORDER BY Assignee.Name]) if (seen.add(a.AssigneeId)) { Choice c = new Choice(); c.value = a.AssigneeId; c.label = a.Assignee.Name; out.add(c); }
        return out;
    }
    /** Managers only. Moves the case and its calendar entry, and keeps clear of the new rep's other calls. */
    @AuraEnabled public static String reassign(Id caseId, Id repId) {
        if (!DC_Access.isManager()) throw problem('Only a manager can move a case.');
        String name; for (Choice c : reps()) if (c.value == repId) name = c.label; if (name == null) throw problem('That person is not on the DriveCue team.');
        Case c = [SELECT AccountId, DC_Reach_Who__c, DC_Reach_At__c, DC_Deadline__c, DC_AI_Data__c, DC_Next_Step__c FROM Case WHERE Id = :caseId]; Case u = new Case(Id = caseId, OwnerId = repId);
        Boolean due = c.DC_Reach_At__c != null && c.DC_Next_Step__c != 'booked' && c.DC_Next_Step__c != 'person';
        if (due) { Datetime start = c.DC_Reach_At__c > Datetime.now() ? c.DC_Reach_At__c : Datetime.now(); Datetime t = DC_Calendar.firstFree(repId, start, c.DC_Deadline__c, person(c).DC_Time_Zone__c, (Map<String, Object>) JSON.deserializeUntyped(c.DC_AI_Data__c)); if (t == null) u.DC_Alert_Person__c = true; else u.DC_Reach_At__c = t; }
        update as system u; if (due || c.DC_Next_Step__c == 'person') DC_Calendar.put(caseId, repId); return 'Moved to ' + name + (u.DC_Alert_Person__c == true ? '. Their calendar is full before the deadline, so keep an eye on it.' : ', with the calendar entry.');
    }
    /** Cases customers sent from the portal wait here until the planner starts them. */
    @AuraEnabled public static Integer startWaiting() {
        List<Case> w = [SELECT Id FROM Case WHERE DC_Next_Step__c = 'sent from the portal' AND OwnerId = :UserInfo.getUserId() LIMIT 5]; for (Case c : w) c.DC_Next_Step__c = 'agent is planning'; update as system w;
        if (!Test.isRunningTest()) for (Case c : w) System.enqueueJob(new DC_CaseService.Job(c.Id)); return w.size();
    }
}
