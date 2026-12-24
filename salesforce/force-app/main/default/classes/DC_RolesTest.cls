@IsTest
private class DC_RolesTest {
    class Quiet extends DC_Agent.Model { public override String ask(String p) { return ''; } }
    static User make(String name, String profile, Id contactId, String permission) {
        User u = new User(FirstName = name, LastName = 'Test', Username = name + '.' + Crypto.getRandomInteger() + '@drivecue.test', Email = 'nobody@example.com', Alias = name.left(7), ProfileId = [SELECT Id FROM Profile WHERE Name = :profile LIMIT 1].Id, ContactId = contactId, TimeZoneSidKey = 'America/Chicago', LocaleSidKey = 'en_US', EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US');
        insert u; insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = :permission].Id); return u;
    }
    static Case add(Id account, Id contact, Id car, Id owner, String next) { Case c = new Case(AccountId = account, ContactId = contact, AssetId = car, OwnerId = owner, Subject = 'DriveCue: s', Description = 'secret words', DC_Tier__c = 'Standard', DC_Next_Step__c = next, DC_Reach_Who__c = 'Ana', DC_Place__c = 'shop', DC_Reason__c = 'secret reason', DC_Reach_At__c = Datetime.now().addHours(1), DC_Deadline__c = Datetime.now().addHours(20), DC_AI_Data__c = '{"known":false,"free":{}}', DC_AI_Next_Steps__c = '1. AI: a'); insert as system c; return c; }
    static User rep, rep2, boss, customer; static Case mine, other; static Asset car;
    static void setup() {
        User admin = new User(Id = UserInfo.getUserId());
        System.runAs(admin) {
            rep = make('Repone', 'Minimum Access - Salesforce', null, 'DriveCue_Rep'); boss = make('Bossy', 'Minimum Access - Salesforce', null, 'DriveCue_Manager');
            if (admin.UserRoleId == null && [SELECT UserRoleId FROM User WHERE Id = :admin.Id].UserRoleId == null) { UserRole r = new UserRole(Name = 'DC test role', DeveloperName = 'DC_test_role'); insert r; update new User(Id = admin.Id, UserRoleId = r.Id); }
        }
        System.runAs(admin) {
            Account a = new Account(Name = 'T', OwnerId = admin.Id); a.DC_Plan__c = 'Standard'; insert as system a; List<Contact> k = new List<Contact>();
            for (String n : new List<String>{ 'Ana', 'Bo' }) k.add(new Contact(FirstName = n, LastName = 'T', AccountId = a.Id, DC_Role__c = n == 'Ana' ? 'authorized adult' : 'account owner', DC_Age__c = 40, DC_Ok_Calls__c = true, DC_Ok_Texts__c = true, DC_Time_Zone__c = 'America/Chicago', Description = 'secret notes')); insert as system k;
            car = new Asset(Name = 'Ana car', AccountId = a.Id, ContactId = k[0].Id); Asset car2 = new Asset(Name = 'Bo car', AccountId = a.Id, ContactId = k[1].Id); insert new List<Asset>{ car, car2 };
            mine = add(a.Id, k[0].Id, car.Id, rep.Id, 'call'); other = add(a.Id, k[1].Id, car2.Id, boss.Id, 'call'); other.DC_Reach_Who__c = 'Bo'; update as system other;
            customer = make('Anacust', 'DriveCue Customer', k[0].Id, 'DriveCue_Customer');
        }
    }
    @IsTest static void repsWorkOnlyTheirOwnCases() {
        setup();
        System.runAs(rep) {
            DC_Planner.ai = new Quiet(); Assert.isFalse(DC_Planner.me().manager); List<DC_Planner.Row> rows = DC_Planner.dayFor(true); Assert.areEqual(1, rows.size(), 'asking for the team still gives a rep only their own'); Assert.areEqual(mine.Id, rows[0].id);
            Assert.isFalse(DC_Planner.suggest(mine.Id).isEmpty()); String t = DC_Planner.suggest(mine.Id)[0].value; Assert.isTrue(DC_Planner.book(mine.Id, t).contains('Booked'), 'a rep can book their own case');
            for (Integer i = 0; i < 4; i++) try { if (i == 0) DC_Planner.suggest(other.Id); if (i == 1) DC_Planner.book(other.Id, t); if (i == 2) DC_Calendar.noAnswer(other.Id); if (i == 3) DC_Planner.reassign(mine.Id, boss.Id); Assert.fail('must be refused ' + i); } catch (AuraHandledException e) { Assert.isTrue(e.getMessage().contains('another rep') || e.getMessage().contains('Only a manager'), e.getMessage()); }
            Assert.isFalse(Schema.sObjectType.Case.fields.DC_Tier__c.isUpdateable()); Assert.isFalse(Schema.sObjectType.Case.isUpdateable()); Assert.isFalse(Schema.sObjectType.Contact.fields.DC_Ok_Calls__c.isUpdateable());
        }
    }
    @IsTest static void managersSeeTheTeamAndMoveCases() {
        setup();
        System.runAs(boss) { DC_Planner.Me m = DC_Planner.me(); Assert.isTrue(m.manager); Assert.isTrue(m.reps.size() >= 2); Assert.areEqual(2, DC_Planner.dayFor(true).size()); Assert.areEqual(1, DC_Planner.dayFor(false).size()); Assert.isTrue(DC_Planner.reassign(other.Id, rep.Id).contains('Moved')); }
        Assert.areEqual(rep.Id, [SELECT OwnerId FROM Case WHERE Id = :other.Id].OwnerId); Assert.areEqual(rep.Id, [SELECT OwnerId FROM Event WHERE WhatId = :other.Id].OwnerId);
        System.runAs(boss) { try { DC_Planner.reassign(other.Id, customer.Id); Assert.fail('not on the team'); } catch (AuraHandledException e) { Assert.isTrue(e.getMessage().contains('not on')); } }
    }
    @IsTest static void customersSeeOnlyTheirOwn() {
        setup();
        System.runAs(customer) {
            DC_Portal.Portal p = DC_Portal.view(); Assert.isFalse(p.demo); Assert.areEqual(1, p.visits.size(), 'not the other adult\'s case'); Assert.areEqual(1, p.cars.size()); Assert.isFalse(JSON.serialize(p).contains('secret'), 'no notes, reasons or messages'); Assert.isTrue(p.visits[0].says.contains('call you'));
            DC_Portal.savePreferences(false, true, 'after 6 PM'); DC_Portal.savePreferences(false, true, 'after 7 PM'); String n = DC_Portal.report(car.Id, 'wipers'); Assert.isNotNull(n); Assert.areEqual(2, DC_Portal.view().visits.size());
            try { DC_Portal.report([SELECT Id FROM Asset WHERE Name = 'Bo car' AND AccountId != null WITH SYSTEM_MODE LIMIT 1].Id, 'x'); Assert.fail('not their car'); } catch (Exception e) { Assert.isNotNull(e); }
        }
        Contact k = [SELECT Description, DC_Ok_Calls__c FROM Contact WHERE FirstName = 'Ana' AND LastName = 'T' WITH SYSTEM_MODE LIMIT 1]; Assert.areEqual('Asked us to reach them: after 7 PM | secret notes', k.Description); Assert.isFalse(k.DC_Ok_Calls__c);
        try { DC_Portal.savePreferences(true, true, ''); Assert.fail('visitors cannot change anything'); } catch (AuraHandledException e) { Assert.isTrue(e.getMessage().contains('demo') || e.getMessage().contains('could not find')); }
    }
    @IsTest static void serviceChoiceAndTimeline() {
        setup(); update as system new Case(Id = mine.Id, DC_AI_Data__c = '{"known":false,"free":{},"problem":"brakes","mobilePlace":null}');
        System.runAs(customer) {
            DC_Portal.Visit v = DC_Portal.view().visits[0]; for (DC_Service.Way w : v.ways) Assert.areNotEqual('bring_in', w.value, 'an unsafe car is never driven in');
            try { DC_Portal.chooseWay(v.caseNumber, 'bring_in'); Assert.fail('unsafe'); } catch (AuraHandledException e) { Assert.isTrue(e.getMessage().contains('not safe')); } DC_Portal.chooseWay(v.caseNumber, 'pick_up');
        }
        System.runAs(rep) {
            DC_Planner.ai = new Quiet(); DC_Planner.book(mine.Id, DC_Planner.suggest(mine.Id)[0].value); Assert.areEqual('Booked', DC_Service.progress(mine.Id)[0].name); Assert.areEqual(1, [SELECT COUNT() FROM Event WHERE WhatId = :mine.Id AND Subject LIKE 'Dispatch%' WITH SYSTEM_MODE]);
            DC_Service.ai = new Says('{"stage":"on_way","message":"Our driver is on the way for $20."}'); DC_Service.Progress p = DC_Service.shopNote(mine.Id, 'leaving now'); Assert.isTrue(p.moved); Assert.isFalse(p.message.contains('$'), 'no prices');
            DC_Service.ai = new Says('{"stage":"on_way","message":"Keys are on the board."}'); Assert.areEqual('We are on the way to your car.', DC_Service.shopNote(mine.Id, 'keys are on the board').message, 'a copied note is replaced');
            DC_Service.ai = new Says('{"stage":"washing","message":"m"}'); try { DC_Service.shopNote(mine.Id, 'x'); Assert.fail('skips steps'); } catch (AuraHandledException e) { Assert.isTrue(e.getMessage().contains('skips')); }
            DC_Service.ai = new Says('{"stage":"booked","message":"m"}'); try { DC_Service.shopNote(mine.Id, 'x'); Assert.fail('goes back'); } catch (AuraHandledException e) { Assert.isTrue(e.getMessage().contains('earlier')); }
            DC_Service.ai = new Says('{"stage":"received","message":"We have your car safely at the shop."}'); DC_Service.shopNote(mine.Id, 'x'); try { DC_Service.next(other.Id); Assert.fail('not theirs'); } catch (AuraHandledException e) { Assert.isNotNull(e); }
        }
        System.runAs(customer) { List<DC_Service.Stage> t = DC_Portal.view().visits[0].timeline; Assert.areEqual(7, t.size()); Assert.areEqual('Car received', t[2].name); Assert.isTrue(t[2].now); Assert.areEqual('We have your car safely at the shop.', t[2].message); Assert.isFalse(t[3].done); }
        System.runAs(rep) { for (Integer i = 0; i < 4; i++) DC_Service.next(mine.Id); } Assert.isTrue([SELECT IsClosed FROM Case WHERE Id = :mine.Id].IsClosed);
        DC_Call c = new DC_Call(new DC_Booking(new Quiet()), '4821', new List<String>{ '2027-01-12 15:00' }, new List<String>{ '2027-01-12 15:00' }, 'America/Chicago'); c.ways = DC_Service.allowed(new Case(DC_AI_Data__c = '{"problem":"wipers","mobilePlace":"mobile_home"}')); c.openMobile = new List<String>{ '2027-01-13 09:00' }; c.bestMobile = c.openMobile;
        c.hear('1'); Assert.isTrue(c.hear('4821').contains('How would you like')); DC_Service.ai = new Says('{"way":"mobile"}'); Assert.isTrue(c.hear('can someone come to my house').contains('January 13')); Assert.areEqual('mobile', c.way);
    }
    class Busy extends DC_Agent.Model { public override String ask(String p) { throw DC_Access.problem('busy'); } }
    @IsTest static void busyAiSendsTheCallToAPerson() {
        DC_Call c = new DC_Call(new DC_Booking(new Busy()), '4821', new List<String>{ '2027-01-12 15:00' }, new List<String>{ '2027-01-12 15:00' }, 'America/Chicago'); c.ways = DC_Service.allowed(new Case(DC_AI_Data__c = '{"problem":"oil_change"}')); DC_Service.ai = new Busy();
        c.hear('1'); c.hear('4821'); c.hear('come get it please'); Assert.areEqual('person', c.outcome);
    }
    class Says extends DC_Agent.Model { String t; Says(String x) { t = x; } public override String ask(String p) { return t; } }
    @IsTest static void trendsAreForManagersAndGrounded() {
        setup(); System.runAs(rep) { try { DC_Trends.view(); Assert.fail('managers only'); } catch (AuraHandledException e) { Assert.isTrue(e.getMessage().contains('manager')); } }
        System.runAs(boss) {
            DC_Trends.Trends t = DC_Trends.view(); Integer sum = 0; for (DC_Trends.Month m : t.months) sum += m.thisYear; Assert.areEqual(t.thisYear, sum, 'the months add up'); Assert.areEqual(12, t.months.size()); Assert.isTrue(t.rows.size() > 5); Assert.isTrue(t.lastYear > 100);
            String good = '{"title":"Reminders","evidence":"Brake cases went from ' + t.rows[0].lastYear + ' to ' + t.rows[0].thisYear + '.","first_test":"Try one month.","measure":"Brake cases"}';
            DC_Trends.ai = new Says('{"summary":"Up from last year.","ideas":[' + good + ',{"title":"Bad","evidence":"Sales rose 9999%.","first_test":"t","measure":"m"}]}'); DC_Trends.Advice a = DC_Trends.improve(); Assert.areEqual(1, a.ideas.size()); Assert.areEqual(1, a.refused);
        }
    }
    @IsTest static void dashboardsLightsAndAnalysis() {
        setup(); User admin = new User(Id = UserInfo.getUserId()); String num = [SELECT CaseNumber FROM Case WHERE Id = :other.Id].CaseNumber, mineNum = [SELECT CaseNumber FROM Case WHERE Id = :mine.Id].CaseNumber;
        Asset late = new Asset(Name = 'Late car', AccountId = mine.AccountId, ContactId = mine.ContactId, DC_Service_Due__c = Date.today().addDays(-10), DC_Miles__c = 41200, DC_Miles_Due__c = 40000), fine = new Asset(Name = 'Fine car', AccountId = mine.AccountId, ContactId = mine.ContactId, DC_Service_Due__c = Date.today().addDays(30)); insert as system new List<Asset>{ late, fine };
        String moves = '{"headline":"One car is 10 days past due.","findings":["Late car is 10 days past due.","There are 987 problems."],"actions":[{"kind":"move_case","ref":"' + num + '","rep":"Repone Test"},{"kind":"open_maintenance","ref":"Late car / Ana"},{"kind":"open_maintenance","ref":"Fine car / Ana"},{"kind":"delete_everything","ref":"' + num + '"}]}';
        System.runAs(rep) {
            DC_Home.Board b = DC_Home.board(true); Assert.areEqual(1, b.open, 'own work only'); Assert.isTrue(b.team.isEmpty()); DC_Home.Car c; for (DC_Home.Car x : b.cars) { Assert.areNotEqual('Fine car', x.name); if (x.name == 'Late car') c = x; } Assert.areEqual('10 days past due, 1200 miles over', c.why);
            DC_Insight.ai = new Says(moves); DC_Insight.Result r = DC_Insight.analyze('team', null); for (DC_Insight.Action a : r.actions) Assert.areNotEqual('move_case', a.kind, 'a rep is never offered this');
            try { DC_Insight.approve('move_case', mineNum, 'Bossy Test'); Assert.fail('reps cannot move cases'); } catch (AuraHandledException e) { Assert.isNotNull(e); } try { DC_Insight.approve('open_case', num, null); Assert.fail('not theirs'); } catch (AuraHandledException e) { Assert.isNotNull(e); }
        }
        System.runAs(boss) {
            DC_Home.Board b = DC_Home.board(true); Assert.areEqual(2, b.open); Assert.isTrue(b.team.size() >= 2); DC_Insight.ai = new Says(moves); DC_Insight.Result r = DC_Insight.analyze('team', null);
            Assert.areEqual(1, r.findings.size(), 'the invented number is dropped'); Assert.areEqual(2, r.actions.size(), JSON.serialize(r.actions)); Assert.areEqual(3, r.refused); Assert.isTrue(DC_Insight.approve('move_case', num, 'Repone Test').contains('Moved')); Assert.isTrue(DC_Insight.approve('open_maintenance', 'Late car / Ana', null).contains('Case opened'));
            try { DC_Insight.approve('open_maintenance', 'Late car / Ana', null); Assert.fail('only one case per car'); } catch (AuraHandledException e) { Assert.isNotNull(e); }
        }
    }
}
