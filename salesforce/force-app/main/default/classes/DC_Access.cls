/** Who may do what. Reps work their own cases. Managers see the team. Checked on the server for every action. */
public without sharing class DC_Access {
    /** DriveCue cases have their own record type, so other apps in the org never mix with them. */
    public static Id caseType() { return Schema.SObjectType.Case.getRecordTypeInfosByDeveloperName().get('DriveCue_Case').getRecordTypeId(); }
    public static Boolean isManager() { return FeatureManagement.checkPermission('DC_Manage'); }
    public static void check(Id caseId) {
        if (isManager()) return;
        if ([SELECT COUNT() FROM Case WHERE Id = :caseId AND OwnerId = :UserInfo.getUserId() WITH SYSTEM_MODE] == 0) throw problem('This case belongs to another rep. Ask a manager to move it to you.');
    }
    public static AuraHandledException problem(String m) { AuraHandledException e = new AuraHandledException(m); e.setMessage(m); return e; }
    /** Slots already used by anyone, whether or not this user can see those bookings. */
    public static Set<String> taken(String kind) {
        Set<String> out = new Set<String>(); String likeText = kind + ' %'; for (ServiceAppointment a : [SELECT DC_Slot_Key__c FROM ServiceAppointment WHERE DC_Slot_Key__c LIKE :likeText WITH SYSTEM_MODE]) out.add(a.DC_Slot_Key__c.substringAfter(' ')); return out;
    }
}
