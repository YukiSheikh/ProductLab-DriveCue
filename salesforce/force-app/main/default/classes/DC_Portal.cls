/** What a customer sees. It returns only the few fields below: never the notes, the AI's reasons, or another adult's words. */
public without sharing class DC_Portal {
    static final Map<String, String> PROMISE = new Map<String, String>{ 'Standard' => 'We reach out within 24 hours, and see your car within 5 days.', 'Priority' => 'We reach out within 4 hours, and see your car within 2 days.' };
    static final Map<String, String> PLACES = new Map<String, String>{ 'shop' => 'Our shop', 'mobile_home' => 'Your home, by a mobile mechanic', 'mobile_work' => 'Your workplace, by a mobile mechanic' };
    public class Car { @AuraEnabled public String id, name, driver, light; }
    public class Visit { @AuraEnabled public List<DC_Service.Stage> timeline = new List<DC_Service.Stage>(); @AuraEnabled public List<DC_Service.Way> ways = new List<DC_Service.Way>(); @AuraEnabled public String way, caseNumber, car, says, detail, appointment, place, who; @AuraEnabled public Integer step; }
    public class Portal { @AuraEnabled public String name, plan, promise, role; @AuraEnabled public Boolean demo, okCalls, okTexts, owner; @AuraEnabled public List<Car> cars = new List<Car>(); @AuraEnabled public List<Visit> visits = new List<Visit>(); }

    static Contact me() {
        Id c = [SELECT ContactId FROM User WHERE Id = :UserInfo.getUserId() WITH SYSTEM_MODE].ContactId; List<Contact> k;
        // Visitors who are not signed in only ever see one made-up customer, and cannot change anything.
        if (c != null) k = [SELECT Id, FirstName, Description, AccountId, Account.DC_Plan__c, DC_Role__c, DC_Ok_Calls__c, DC_Ok_Texts__c, DC_Time_Zone__c FROM Contact WHERE Id = :c AND Account.DC_Plan__c != null WITH SYSTEM_MODE];
        else k = [SELECT Id, FirstName, Description, AccountId, Account.DC_Plan__c, DC_Role__c, DC_Ok_Calls__c, DC_Ok_Texts__c, DC_Time_Zone__c FROM Contact WHERE FirstName = 'Grace' AND Account.Name = 'Okafor family (made up)' WITH SYSTEM_MODE LIMIT 1];
        if (k.isEmpty()) throw DC_Access.problem('We could not find your car care plan. Please call us.'); return k[0];
    }
    static Boolean signedIn() { return [SELECT ContactId FROM User WHERE Id = :UserInfo.getUserId() WITH SYSTEM_MODE].ContactId != null; }
    @AuraEnabled public static Portal view() {
        Contact k = me(); Portal p = new Portal(); p.name = k.FirstName; p.plan = k.Account.DC_Plan__c; p.promise = PROMISE.get(p.plan); p.role = k.DC_Role__c; p.demo = !signedIn(); p.okCalls = k.DC_Ok_Calls__c; p.okTexts = k.DC_Ok_Texts__c; p.owner = k.DC_Role__c == 'account owner';
        for (Asset a : [SELECT Id, Name, ContactId, Contact.FirstName, DC_Service_Due__c, DC_Miles__c, DC_Miles_Due__c FROM Asset WHERE AccountId = :k.AccountId WITH SYSTEM_MODE ORDER BY Name]) if (p.owner || a.ContactId == k.Id) { Car c = new Car(); c.id = a.Id; c.name = a.Name; c.driver = a.Contact.FirstName; c.light = DC_Home.late(a); p.cars.add(c); }
        List<Case> cases = [SELECT CaseNumber, ContactId, Contact.FirstName, Contact.DC_Age__c, Asset.Name, DC_Next_Step__c, DC_Tier__c, DC_Reach_Who__c, DC_Reach_At__c, DC_Place__c, DC_Service_Way__c, DC_Stage__c, DC_Timeline__c, DC_AI_Data__c, (SELECT Id FROM WorkOrders) FROM Case WHERE AccountId = :k.AccountId AND DC_Next_Step__c != null WITH SYSTEM_MODE ORDER BY CreatedDate DESC LIMIT 20];
        Map<Id, Datetime> times = new Map<Id, Datetime>(); Set<Id> orders = new Set<Id>(); for (Case c : cases) for (WorkOrder w : c.WorkOrders) orders.add(w.Id);
        for (ServiceAppointment a : [SELECT ParentRecordId, SchedStartTime FROM ServiceAppointment WHERE ParentRecordId IN :orders WITH SYSTEM_MODE]) times.put(a.ParentRecordId, a.SchedStartTime);
        for (Case c : cases) {
            Boolean mine = c.ContactId == k.Id || c.DC_Reach_Who__c == k.FirstName, myChild = p.owner && c.Contact.DC_Age__c < 18; if (!mine && !myChild && !p.owner) continue;
            Visit v = new Visit(); v.caseNumber = c.CaseNumber; v.car = c.Asset?.Name; v.who = c.Contact.FirstName; Datetime at; for (WorkOrder w : c.WorkOrders) at = times.get(w.Id);
            v.way = DC_Service.WAYS.get(c.DC_Service_Way__c); v.timeline = DC_Service.timeline(c, k.DC_Time_Zone__c);
            if (c.DC_Reach_Who__c == k.FirstName && c.DC_Stage__c == null && c.DC_Next_Step__c != 'person' && c.DC_Reach_At__c != null) v.ways = DC_Service.allowed(c);
            Boolean toMe = c.DC_Reach_Who__c == k.FirstName;
            if (at != null) { v.step = 3; v.says = 'Repair booked'; v.appointment = at.format('EEEE, MMMM d, h:mm a', k.DC_Time_Zone__c); v.place = PLACES.get(c.DC_Place__c); }
            else if (c.DC_Next_Step__c == 'person') { v.step = 1; v.says = 'A person from our team is on it'; v.detail = 'If anyone is hurt or in danger, call 911.'; }
            else if (c.DC_Reach_At__c == null) { v.step = 0; v.says = 'We got your request'; v.detail = 'We are finding the best time to reach you.'; }
            else { v.step = 2; v.says = toMe ? 'We\'ll ' + (c.DC_Next_Step__c == 'text' ? 'text' : 'call') + ' you' : 'We\'ll contact ' + c.DC_Reach_Who__c; if (toMe) v.detail = c.DC_Reach_At__c.format('EEEE, MMMM d, \'around\' h:mm a', k.DC_Time_Zone__c); }
            p.visits.add(v);
        }
        return p;
    }
    static Contact signedInOnly() { if (!signedIn()) throw DC_Access.problem('This is a demo with a made-up customer, so nothing can be changed.'); return me(); }
    /** The customer controls how we reach them. Their words go first in the agent's notes, and beat any guess. */
    @AuraEnabled public static void savePreferences(Boolean okCalls, Boolean okTexts, String bestTime) {
        Contact k = signedInOnly(); String old = k.Description == null ? '' : k.Description.replaceAll('(?s)^Asked us to reach them: .*?\\| ', '');
        String said = bestTime == null ? '' : bestTime.replaceAll('[|\\r\\n]', ' ').trim().left(120); update as system new Contact(Id = k.Id, DC_Ok_Calls__c = okCalls == true, DC_Ok_Texts__c = okTexts == true, Description = (said == '' ? '' : 'Asked us to reach them: ' + said + ' | ') + old);
    }
    /** The customer picks how the car is serviced. The same safety rules apply here. */
    @AuraEnabled public static void chooseWay(String caseNumber, String way) {
        Contact k = signedInOnly(); List<Case> c = [SELECT Id FROM Case WHERE CaseNumber = :caseNumber AND AccountId = :k.AccountId AND DC_Reach_Who__c = :k.FirstName WITH SYSTEM_MODE]; if (c.isEmpty()) throw DC_Access.problem('We could not find that request.'); DC_Service.save(c[0].Id, way);
    }
    @AuraEnabled public static String report(Id carId, String message) {
        Contact k = signedInOnly(); if (String.isBlank(message)) throw DC_Access.problem('Tell us what is wrong with the car first.');
        List<Asset> a = [SELECT Id, ContactId, Account.OwnerId FROM Asset WHERE Id = :carId AND AccountId = :k.AccountId WITH SYSTEM_MODE]; if (a.isEmpty() || (k.DC_Role__c != 'account owner' && a[0].ContactId != k.Id)) throw DC_Access.problem('Choose one of your cars.');
        List<Entitlement> e = [SELECT Id FROM Entitlement WHERE AccountId = :k.AccountId AND Name = 'DriveCue car care plan' WITH SYSTEM_MODE LIMIT 1];
        Case c = new Case(RecordTypeId = DC_Access.caseType(), AccountId = k.AccountId, ContactId = k.Id, AssetId = carId, OwnerId = a[0].Account.OwnerId, EntitlementId = e.isEmpty() ? null : e[0].Id, Subject = 'DriveCue: car problem', Description = message.left(1000), Origin = 'Web', DC_Next_Step__c = 'sent from the portal'); insert as system c;
        return [SELECT CaseNumber FROM Case WHERE Id = :c.Id WITH SYSTEM_MODE].CaseNumber;
    }
}
