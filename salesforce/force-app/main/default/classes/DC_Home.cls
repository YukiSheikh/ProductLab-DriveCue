/** Numbers for the home dashboards. A rep gets their own work. Only a manager can ask for the team. */
public with sharing class DC_Home {
    public class Car { @AuraEnabled public String id, name, driver, family, why, caseNumber; }
    public class Load { @AuraEnabled public String name, id; @AuraEnabled public Integer open = 0, soon = 0, person = 0; }
    public class Board { @AuraEnabled public Integer open = 0, soon = 0, person = 0, booked = 0, onTime = 0, late = 0; @AuraEnabled public List<DC_Planner.Row> next = new List<DC_Planner.Row>(); @AuraEnabled public List<Car> cars; @AuraEnabled public List<Load> team = new List<Load>(); }

    /** Why a car is past due, in words, or null when it is up to date. */
    public static String late(Asset a) {
        Integer days = a.DC_Service_Due__c == null ? 0 : a.DC_Service_Due__c.daysBetween(Date.today()), miles = a.DC_Miles__c == null || a.DC_Miles_Due__c == null ? 0 : (Integer) (a.DC_Miles__c - a.DC_Miles_Due__c); if (days <= 0 && miles <= 0) return null;
        return days > 0 ? days + (days == 1 ? ' day' : ' days') + ' past due' + (miles > 0 ? ', ' + miles + ' miles over' : '') : miles + ' miles over';
    }
    /** Cars past their maintenance date or miles. These get the check engine light. */
    @AuraEnabled public static List<Car> pastDue() {
        List<Car> out = new List<Car>(); Map<Id, Car> byId = new Map<Id, Car>();
        for (Asset a : [SELECT Id, Name, Contact.FirstName, Account.Name, DC_Service_Due__c, DC_Miles__c, DC_Miles_Due__c FROM Asset WHERE Account.DC_Plan__c != null ORDER BY DC_Service_Due__c ASC NULLS LAST LIMIT 200]) {
            String why = late(a); if (why == null) continue;
            Car c = new Car(); c.id = a.Id; c.name = a.Name; c.driver = a.Contact.FirstName; c.family = a.Account.Name; c.why = why; out.add(c); byId.put(a.Id, c);
        }
        for (Case k : [SELECT AssetId, CaseNumber FROM Case WHERE AssetId IN :byId.keySet() AND IsClosed = false AND DC_Next_Step__c != null]) byId.get(k.AssetId).caseNumber = k.CaseNumber; return out;
    }
    @AuraEnabled public static Board board(Boolean team) {
        Boolean all = team == true && DC_Access.isManager(); Board b = new Board(); Datetime soon = Datetime.now().addHours(1); Map<String, Load> loads = new Map<String, Load>(); Set<Id> ids = new Set<Id>();
        if (all) for (DC_Planner.Choice c : DC_Planner.me().reps) { Load l = new Load(); l.name = c.label; l.id = c.value; loads.put(c.value, l); }
        for (DC_Planner.Row r : DC_Planner.dayFor(all)) {
            ids.add(r.id); if (r.next == 'booked') { b.booked++; continue; } b.open++; Load l = loads.get(r.ownerId); if (l != null) l.open++;
            if (r.next == 'person') { b.person++; if (l != null) l.person++; } else if (r.deadline != null && r.deadline < soon) { b.soon++; if (l != null) l.soon++; }
            b.next.add(r);
        }
        for (CaseMilestone m : [SELECT IsViolated FROM CaseMilestone WHERE CaseId IN :ids AND MilestoneType.Name LIKE 'DriveCue%' AND (IsCompleted = true OR IsViolated = true) WITH SYSTEM_MODE]) if (m.IsViolated) b.late++; else b.onTime++;
        b.team = loads.values(); b.cars = pastDue(); return b;
    }
}
