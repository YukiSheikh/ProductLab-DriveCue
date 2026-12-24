@IsTest
private class DC_BookingTest {
    class Fake extends DC_Agent.Model { List<String> answers; Fake(List<String> a) { answers = a; } public override String ask(String p) { return answers.isEmpty() ? '' : answers.remove(0); } }
    static String GOOD = '{"opening":"Hi Ana, this is Sam from Torkit QuenchIt about your service request.","why_now":"w","next_steps":[{"owner":"AI","step":"Send the link"},{"owner":"Rep","step":"Call Ana"}],"avoid":"a","handoff":"Kid reported it. Ana is the contact."}';
    static List<String> OPEN = new List<String>{ '2027-01-12 15:00', '2027-01-12 17:00', '2027-01-13 09:00' };
    static DC_Call call(List<String> answers) { return new DC_Call(new DC_Booking(new Fake(answers)), '4821', OPEN, new List<String>{ OPEN[0], OPEN[1] }, 'America/Chicago'); }

    @IsTest static void openTimesRespectTheTierAndSkipTakenOnes() {
        Datetime now = Datetime.newInstanceGmt(2027, 1, 12, 18, 30, 0);     // Tuesday 12:30 in Chicago
        List<String> u = DC_Booking.openTimes(now, 'America/Chicago', 'Urgent', new Set<String>{ '2027-01-12 17:00' });
        Assert.areEqual('2027-01-12 15:00', u[0]); Assert.isFalse(u.contains('2027-01-12 17:00')); Assert.areEqual('2027-01-13 17:00', u[u.size() - 1]);
        for (String t : DC_Booking.openTimes(now, 'America/Chicago', 'Standard', new Set<String>())) Assert.isFalse(t.startsWith('2027-01-17'), 'closed on Sunday');
        List<String> eve = DC_Booking.openTimes(Datetime.newInstanceGmt(2026, 12, 24, 22, 0, 0), 'America/Chicago', 'Urgent', new Set<String>()); Assert.isFalse(eve.isEmpty()); for (String t : eve) Assert.isTrue(t.startsWith('2026-12-26'), 'closed on December 25');
    }
    @IsTest static void offersOnlyOpenTimes() {
        Assert.areEqual(new List<String>{ OPEN[1] }, new DC_Booking(new Fake(new List<String>{ '{"times":[{"at":"2027-01-12 03:00","fits":true},{"at":"2027-01-12 15:00","fits":false},{"at":"2027-01-12 17:00","fits":true}]}' })).offer('n', 'shop', OPEN));
        Assert.areEqual(OPEN[0], new DC_Booking(new Fake(new List<String>{ 'oops' })).offer('n', 'shop', OPEN)[0]);
    }
    @IsTest static void aTimeThatIsNotOpenIsNeverPicked() { Assert.areEqual('unclear', new DC_Booking(new Fake(new List<String>{ '{"kind":"pick","at":"2027-01-12 03:00"}' })).understand('x', OPEN, OPEN).kind); }
    @IsTest static void keypadCallBooks() {
        DC_Call c = call(new List<String>()); Assert.isFalse(c.hello().containsIgnoreCase('brake')); c.hear('1'); Assert.areEqual('code', c.step);
        Assert.isFalse(c.hear('0000').contains('January'), 'no details before the right code'); Assert.isTrue(c.hear('4821').contains('January 12')); c.hear('2'); c.hear('1'); Assert.areEqual('booked', c.outcome); Assert.areEqual(OPEN[1], c.picked);
    }
    @IsTest static void spokenReplyIsReadBackBeforeBooking() {
        DC_Call c = call(new List<String>{ '{"kind":"pick","at":"2027-01-13 09:00"}', '{"kind":"other_times","at":""}' }); c.hear('1'); c.hear('4821');
        Assert.isTrue(c.hear('tomorrow morning').contains('Press 1 to book')); Assert.isNull(c.outcome); c.hear('2'); Assert.isTrue(c.hear('none of those').contains('January 13'));
    }
    @IsTest static void briefsAreChecked() {
        DC_Agent.Situation s = new DC_Agent.Situation(); s.message = 'My brakes are grinding'; s.reporter = 'Kid'; s.people = new List<DC_Agent.Person>(); DC_Agent.Person k = new DC_Agent.Person(); k.name = 'Kid'; k.age = 16; k.role = 'driver'; s.people.add(k);
        DC_Agent.Result r = new DC_Agent.Result(); r.problem = 'brakes'; r.action = 'call'; r.to = 'Ana';
        for (String bad : new List<String>{ GOOD.replace('your service request', 'your brakes'), GOOD.replace('Send the link', 'Offer it for $50'), GOOD.replace('Call Ana', 'Call Kid'), GOOD.replace('Ana is the contact', 'She is the contact'), GOOD.replace('"owner":"AI"', '"owner":"Boss"'), 'junk' }) {
            DC_Brief.Brief b = new DC_Brief(new Fake(new List<String>{ bad, bad })).write(s, r); Assert.isTrue(b.standard, bad); Assert.areEqual(2, b.blocked.size());
        }
        Assert.isFalse(new DC_Brief(new Fake(new List<String>{ 'junk', GOOD })).write(s, r).standard);
        r.danger = true; r.action = 'person'; Assert.isTrue(new DC_Brief(new Fake(new List<String>{ GOOD, GOOD })).write(s, r).next_steps[0].step.contains('safe'), 'danger starts with safety');
    }
    @IsTest static void exitsWork() {
        DC_Call c = call(new List<String>()); c.hear('9'); Assert.isTrue(c.stopCalls); Assert.areEqual('stopped', c.outcome);
        c = call(new List<String>()); c.hear('2'); Assert.areEqual('later', c.outcome); c = call(new List<String>()); c.hear('0'); Assert.areEqual('person', c.outcome);
        c = call(new List<String>()); c.hear('1'); c.hear('1'); c.hear('2'); c.hear('3'); Assert.areEqual('person', c.outcome, 'three wrong codes go to a person');
        for (String k : new List<String>{ 'person', 'stop', 'later' }) { c = call(new List<String>{ '{"kind":"' + k + '"}' }); c.hear('1'); c.hear('4821'); c.hear('words'); Assert.areEqual(k == 'stop' ? 'stopped' : k, c.outcome); }
    }
    @IsTest static void caseIsPlannedAndASlotIsBookedOnce() {
        User me = new User(Id = UserInfo.getUserId());
        System.runAs(me) { Id ps = [SELECT Id FROM PermissionSet WHERE Name = 'DriveCue_Demo'].Id; if ([SELECT COUNT() FROM PermissionSetAssignment WHERE AssigneeId = :me.Id AND PermissionSetId = :ps] == 0) insert new PermissionSetAssignment(AssigneeId = me.Id, PermissionSetId = ps); }
        System.runAs(me) { planAndBook(); }
    }
    static void planAndBook() {
        Account a = new Account(Name = 'T', DC_Plan__c = 'Standard'); insert a; Contact k = new Contact(FirstName = 'Ana', LastName = 'T', AccountId = a.Id, DC_Role__c = 'account owner', DC_Age__c = 40, DC_Ok_Calls__c = true, DC_Ok_Texts__c = true, DC_Time_Zone__c = 'America/Chicago'); insert k;
        Asset car = new Asset(Name = 'Car', AccountId = a.Id, ContactId = k.Id); insert car; List<Id> ids = new List<Id>();
        for (Integer i = 0; i < 2; i++) { DC_CaseService.Report r = new DC_CaseService.Report(); r.contactId = k.Id; r.assetId = car.Id; r.message = 'Oil change please'; ids.addAll(DC_CaseService.report(new List<DC_CaseService.Report>{ r })); }
        for (Id i : ids) DC_CaseService.plan(i, new DC_Agent(new Fake(new List<String>{ '{"problem":"oil_change","danger":false,"contact_instead":"","summary":"Oil change is due"}', '{"reason":"r","to":"Ana","known":false,"free":{},"prefers":"none","parked":"no"}' })), new DC_Brief(new Fake(new List<String>{ GOOD })));
        Case c = [SELECT DC_Tier__c, DC_Next_Step__c, DC_Reach_Who__c, DC_Place__c, DC_Reach_At__c, DC_Deadline__c FROM Case WHERE Id = :ids[0]]; Assert.areEqual('Standard', c.DC_Tier__c); Assert.areEqual('text', c.DC_Next_Step__c); Assert.areEqual('Ana', c.DC_Reach_Who__c); Assert.isTrue(c.DC_Reach_At__c <= c.DC_Deadline__c);
        List<Event> cal = [SELECT StartDateTime, EndDateTime, Description, WhoId FROM Event WHERE WhatId IN :ids ORDER BY StartDateTime]; Assert.areEqual(2, cal.size()); Assert.isTrue(cal[1].StartDateTime >= cal[0].EndDateTime, 'two outreach calls never overlap'); Assert.isTrue(cal[0].Description.contains('Send the link')); Assert.areEqual(k.Id, cal[0].WhoId);
        for (Integer i = 1; i <= 3; i++) { String next = DC_Calendar.noAnswer(ids[1]); if (i == 3) Assert.isTrue(next.contains('person')); } Assert.areEqual('Escalated', [SELECT Status FROM Case WHERE Id = :ids[1]].Status);
        DC_Planner.Row row; for (DC_Planner.Row x : DC_Planner.day()) if (x.id == ids[0]) row = x; Assert.areEqual('Ana', row.who); Assert.areEqual(2, row.steps.size()); Assert.areEqual('AI', row.steps[0].owner); Assert.isFalse(DC_Planner.cars().isEmpty());
        DC_Planner.ai = new Fake(new List<String>{ '{"kind":"stop"}' }); List<DC_Planner.Choice> two = DC_Planner.suggest(ids[0]); Assert.areEqual(2, two.size());
        Assert.areEqual('stop', DC_Planner.customerSaid(ids[1], 'never call again', new List<String>{ two[0].value }).kind); Assert.isFalse([SELECT DC_Ok_Calls__c FROM Contact WHERE Id = :k.Id].DC_Ok_Calls__c, 'a stop request is saved at once');
        update new Contact(Id = k.Id, DC_Ok_Calls__c = true); DC_Call nine = call(new List<String>()); nine.hear('9'); DC_CaseService.finishCall(ids[1], nine); Assert.isFalse([SELECT DC_Ok_Calls__c FROM Contact WHERE Id = :k.Id].DC_Ok_Calls__c, 'pressing 9 is saved');
        Assert.isTrue(DC_Planner.book(ids[1], two[1].value).contains('Booked')); Assert.areEqual(0, [SELECT COUNT() FROM Event WHERE WhatId = :ids[1] AND StartDateTime > :Datetime.now().addMinutes(1)], 'booked cases leave the outreach list');
        try { DC_Planner.book(ids[0], '2027-01-12 03:00'); Assert.fail('a closed time must be refused'); } catch (AuraHandledException e) { Assert.isNotNull(e); }
        DC_Call yes = call(new List<String>()); for (String x : new List<String>{ '1', '4821', '1', '1' }) yes.hear(x); Assert.isTrue(DC_CaseService.finishCall(ids[0], yes)); Assert.isNull(DC_CaseService.book(ids[1], '2027-01-12 15:00'), 'the same slot cannot be booked twice');
        Assert.areEqual(2, [SELECT COUNT() FROM WorkOrder WHERE CaseId IN :ids], 'one from the planner, one booked directly, none for the refused one'); Assert.isTrue(DC_CaseService.taken('shop').contains('2027-01-12 15:00'));
    }
    @IsTest static void briefGreetsTheContactNotTheReporter() {
        DC_Agent.Situation s = new DC_Agent.Situation(); s.reporter = 'Quinn'; s.message = 'm'; DC_Agent.Person a = new DC_Agent.Person(), b = new DC_Agent.Person(); a.name = 'Quinn'; a.age = 22; b.name = 'Grace'; b.age = 36; s.people = new List<DC_Agent.Person>{ a, b };
        DC_Agent.Result r = new DC_Agent.Result(); r.to = 'Grace'; r.action = 'call'; r.danger = false; r.problem = 'wipers'; r.place = 'shop'; r.at_time = '2027-01-15 09:00';
        String tail = '"why_now":"w","next_steps":[{"owner":"Rep","step":"Reach Grace"},{"owner":"AI","step":"Offer times"}],"avoid":"a","handoff":"Quinn reported it. Contact Grace."}';
        DC_Brief.Brief x = new DC_Brief(new Fake(new List<String>{ '{"opening":"Hello Quinn",' + tail, '{"opening":"Hello Grace",' + tail })).write(s, r); Assert.isFalse(x.standard); Assert.areEqual('Hello Grace', x.opening); Assert.isTrue(x.blocked[0].contains('not mention Quinn'));
    }
}
