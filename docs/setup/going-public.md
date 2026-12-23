# Before something goes public

Three things of Chairside become public: the repository, the website, and the app. Publishing cannot be undone, so go through the list each time something new goes out.

## The repository

It is public already. Before a branch is merged:

- [ ] `dart run chairside_engine check` passes, with `zero_banned_vendors_and_secrets` among the checks
- [ ] No key, token, or `.pem` file was ever committed on the branch, not even in a commit that a later one reverts
- [ ] No abstract, draft, or text of a source stands in a test, an issue, or a log. Samples are written for the project.
- [ ] No name, email, or address of a private person stands in a file. `editorial@readchairside.com` is the only contact.
- [ ] Pictures show only sample stories

If a secret was pushed, replace it first and clean up later. A secret that was public for a minute has leaked.

## The website

Before the first deployment, and after every larger change to its words:

- [ ] The owner has read every page and agrees with what it says in their name. The [corrections](https://readchairside.com/corrections), [privacy](https://readchairside.com/privacy), and [support](https://readchairside.com/support) pages make promises.
- [ ] `dart test apps/chairside_site` passes
- [ ] It says honestly what does not exist yet: the app in the store, the review of 30 stories, tests with disabled readers
- [ ] The mailbox `editorial@readchairside.com` receives mail, and someone reads it

`deploy-site` then checks the live pages by itself.

## The first automatic edition

- [ ] Everything in [the gate of phase 4](../roadmap.md#the-gate-of-phase-4) is done
- [ ] The `smoke` mode reports that the signing key is trusted
- [ ] The result of the review is on the website, with every error

## The app

- [ ] The [steps to a release](../app-store.md#steps-to-a-release) are done in order
- [ ] A release build contains no test code and no sample story. The iOS workflow looks for both.
- [ ] A live edition opens on a real device that has never seen a test edition
