/** Keeps the rep's Salesforce calendar in step with the agent's plan: right time for the customer, no clashes for the rep, and a brief on every entry. */
public without sharing class DC_Calendar {
    static final Integer LENGTH = 15, MAX_TRIES = 3, WAIT_HOURS = 3;

    /** The first 15-minute gap in the rep's calendar that is also a good time for the customer. Null if there is none before the deadline. */
    public static Datetime firstFree(Id rep, Datetime start, Datetime due, String zone, Map<String, Object> ai) {
        List<Event> busy = [SELECT StartDateTime, EndDateTime FROM Event WHERE OwnerId = :rep AND EndDateTime > :start AND StartDateTime < :due WITH SYSTEM_MODE]; Datetime t = start; Boolean onGoodTime = good(start, zone, ai);
        while (t <= due) {
            Boolean ok = allowed(t, zone) && (!onGoodTime || good(t, zone, ai)); Datetime e = t.addMinutes(LENGTH);
            for (Event b : busy) if (b.StartDateTime < e && b.EndDateTime > t) ok = false;
            if (ok) return t; t = t.addMinutes(LENGTH);
        }
        return null;
    }
    static Integer minuteOf(Datetime t, String zone) { return Integer.valueOf(t.format('H', zone)) * 60 + Integer.valueOf(t.format('m', zone)); }
    static Boolean allowed(Datetime t, String zone) { Integer m = minuteOf(t, zone); return m >= DC_Agent.OPEN_HOUR * 60 && m < DC_Agent.CLOSE_HOUR * 60; }
    /** True when the AI's reading of the customer's routine says they can be reached then. */
    static Boolean good(Datetime t, String zone, Map<String, Object> ai) {
        Object f = ai?.get('free'); if (!(f instanceof Map<String, Object>)) return false; Object day = ((Map<String, Object>) f).get(t.format('EEE', zone)); if (!(day instanceof List<Object>)) return false;
        for (Object o : (List<Object>) day) { List<String> x = String.valueOf(o).split('[-:]'); if (x.size() == 4) { Integer m = minuteOf(t, zone); if (m >= Integer.valueOf(x[0].trim()) * 60 + Integer.valueOf(x[1].trim()) && m < Integer.valueOf(x[2].trim()) * 60 + Integer.valueOf(x[3].trim())) return true; } }
        return false;
    }
    /** Adds or moves the case's entry on the rep's calendar. */
    public static void put(Id caseId, Id rep) {
        Case c = [SELECT AccountId, Subject, DC_Next_Step__c, DC_Reach_Who__c, DC_Reach_At__c, DC_Deadline__c, DC_Tier__c, DC_Reason__c, DC_AI_Next_Steps__c, DC_AI_Data__c, DC_Alert_Person__c FROM Case WHERE Id = :caseId];
        Map<String, Object> d = (Map<String, Object>) JSON.deserializeUntyped(c.DC_AI_Data__c); Boolean now = c.DC_Next_Step__c == 'person'; List<Event> old = [SELECT Id FROM Event WHERE WhatId = :caseId AND Subject LIKE 'DriveCue%' WITH SYSTEM_MODE LIMIT 1];
        Event e = old.isEmpty() ? new Event(WhatId = caseId, OwnerId = rep) : old[0]; e.StartDateTime = now ? Datetime.now() : c.DC_Reach_At__c; e.EndDateTime = e.StartDateTime.addMinutes(LENGTH); e.IsReminderSet = true; e.ReminderDateTime = e.StartDateTime.addMinutes(-10);
        List<Contact> k = [SELECT Id, DC_Time_Zone__c FROM Contact WHERE AccountId = :c.AccountId AND FirstName = :c.DC_Reach_Who__c LIMIT 1]; if (!k.isEmpty()) e.WhoId = k[0].Id;
        e.Subject = ('DriveCue: ' + (now ? 'a person is needed now' : c.DC_Next_Step__c + ' ' + c.DC_Reach_Who__c) + ' (' + c.DC_Tier__c + ')').left(255);
        e.Description = c.Subject.removeStart('DriveCue: ') + (k.isEmpty() ? '' : '\nTheir local time: ' + e.StartDateTime.format('EEE h:mm a', k[0].DC_Time_Zone__c)) + '\nWhy: ' + c.DC_Reason__c + '\n\nOpen with: ' + d.get('opening') + '\n\nNext steps\n' + c.DC_AI_Next_Steps__c + '\n\nAvoid: ' + d.get('avoid') + '\n\nHandoff: ' + d.get('handoff');
        e.OwnerId = rep; upsert as system e;
    }
    /** The rep got no answer. Moves the entry to the next good time, or hands the case to a person after three tries or when time runs out. */
    @AuraEnabled public static String noAnswer(Id caseId) {
        DC_Access.check(caseId); Case c = [SELECT OwnerId, AccountId, DC_Tries__c, DC_Reach_Who__c, DC_Deadline__c, DC_AI_Data__c FROM Case WHERE Id = :caseId]; Integer tries = (Integer) (c.DC_Tries__c == null ? 0 : c.DC_Tries__c) + 1; Case u = new Case(Id = caseId, DC_Tries__c = tries);
        Contact k = [SELECT DC_Time_Zone__c FROM Contact WHERE AccountId = :c.AccountId AND FirstName = :c.DC_Reach_Who__c LIMIT 1]; Map<String, Object> d = (Map<String, Object>) JSON.deserializeUntyped(c.DC_AI_Data__c);
        Datetime after = Datetime.now().addHours(WAIT_HOURS), next; Boolean known = d.get('known') == true;
        for (Datetime t = after; next == null && t < c.DC_Deadline__c; t = t.addMinutes(LENGTH)) if (allowed(t, k.DC_Time_Zone__c) && (!known || good(t, k.DC_Time_Zone__c, d))) next = t;
        if (next != null) next = firstFree(c.OwnerId, next, c.DC_Deadline__c, k.DC_Time_Zone__c, d);
        if (tries >= MAX_TRIES || next == null) { u.DC_Next_Step__c = 'person'; u.Status = 'Escalated'; u.DC_Alert_Person__c = true; update as system u; put(caseId, c.OwnerId); return tries >= MAX_TRIES ? 'Three tries made. A person takes over.' : 'No good time is left before the deadline. A person takes over.'; }
        u.DC_Reach_At__c = next; update as system u; put(caseId, c.OwnerId); return 'Moved to ' + next.format('EEEE h:mm a', k.DC_Time_Zone__c) + ', their time.';
    }
}
