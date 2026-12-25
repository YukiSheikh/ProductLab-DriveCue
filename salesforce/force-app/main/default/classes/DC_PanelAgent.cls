/** Finds this app's own agent, so Salesforce's Agentforce panel opens with Torque. */
public with sharing class DC_PanelAgent {
    @AuraEnabled(cacheable=true)
    public static Id agentId() {
        List<BotDefinition> b = [SELECT Id FROM BotDefinition WHERE DeveloperName = 'Torque' WITH SYSTEM_MODE LIMIT 1];
        return b.isEmpty() ? null : b[0].Id;
    }
}
